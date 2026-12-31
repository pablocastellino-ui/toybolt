extends CompositorEffect
## Desenfoque de movimiento de la cámara de carrera, proporcional a lo que cada cosa se mueve en
## pantalla e independiente de los fotogramas por segundo. Corre después de lo transparente y antes
## de la profundidad de campo y del postproceso. También dibuja el aire caliente de las naves. Sin dispositivo de dibujo (--headless) no se crea.

const SHADER_FILE: RDShaderFile = preload("res://presentation/motion_blur.glsl")
## Obturador de 180° a 60 Hz, en segundos.
const SHUTTER: float = 0.5 / 60.0
## Largo máximo del barrido, en fracción del alto de la pantalla.
const MAX_LENGTH: float = 0.035
## Un giro o un salto mayor de la cámara en un fotograma es un corte: no se barre.
const CUT_DISTANCE: float = 10.0
const CUT_ANGLE: float = 0.4
const MAX_SPOTS: int = 16
const MAX_HEAT: int = 16
## Bytes de las zonas nítidas y del aire caliente en el buffer.
const SPOT_BYTES: int = MAX_SPOTS * 16
const HEAT_BYTES: int = MAX_HEAT * 32
const CONTEXT: StringName = &"speed_blur"
const BUFFER: StringName = &"blurred"

## De 0 (apagado) a 1.
var amount: float = 0.0
var samples: int = 8
var frame_delta: float = 1.0 / 60.0
## La cámara la aumenta en cada corte: el fotograma siguiente no se barre.
var cuts: int = 0
## Zonas que quedan nítidas: centro en UV (x, y) y radio en alturas de pantalla (z).
var spots: PackedVector4Array = PackedVector4Array()
## Aire caliente: punto del mundo (x, y, z) y fuerza (w), con el radio en `heat_radius`.
var heat: PackedVector4Array = PackedVector4Array()
var heat_radius: float = 0.7
var time: float = 0.0

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _linear: RID
var _spot_buffer: RID
var _previous: Projection
var _previous_transform: Transform3D
var _previous_cuts: int = -1


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	needs_motion_vectors = true
	_rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_create)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		for rid: RID in [_shader, _sampler, _linear, _spot_buffer]:
			if rid.is_valid():
				_rd.free_rid(rid)


func _create() -> void:
	_shader = _rd.shader_create_from_spirv(SHADER_FILE.get_spirv())
	_pipeline = _rd.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	_sampler = _rd.sampler_create(state)
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(state)
	_spot_buffer = _rd.storage_buffer_create(SPOT_BYTES + HEAT_BYTES)


func _render_callback(_type: int, render_data: RenderData) -> void:
	if not _pipeline.is_valid():
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene: RenderSceneData = render_data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	var size: Vector2i = buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var camera: Transform3D = scene.get_cam_transform()
	# De mundo a la pantalla del motor: profundidad invertida e Y hacia abajo.
	var view_projection: Projection = Projection.create_depth_correction(true) \
			* scene.get_cam_projection() * Projection(camera.affine_inverse())
	var cut: bool = cuts != _previous_cuts \
			or camera.origin.distance_to(_previous_transform.origin) > CUT_DISTANCE \
			or camera.basis.z.angle_to(_previous_transform.basis.z) > CUT_ANGLE
	var reprojection: Projection = _previous * view_projection.inverse()
	_previous = view_projection
	_previous_transform = camera
	_previous_cuts = cuts
	if cut:
		reprojection = Projection.IDENTITY
	# En el fotograma de un corte no se barre.
	var factor: float = 0.0 if cut else amount
	var hot: PackedFloat32Array = _project_heat(view_projection, scene.get_cam_projection())
	if factor <= 0.001 and hot.is_empty():
		return
	if not buffers.has_texture(CONTEXT, BUFFER):
		buffers.create_texture(CONTEXT, BUFFER, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
				RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
				| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT,
				RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var count: int = mini(spots.size(), MAX_SPOTS)
	if count > 0:
		var bytes: PackedByteArray = spots.slice(0, count).to_byte_array()
		_rd.buffer_update(_spot_buffer, 0, bytes.size(), bytes)
	if not hot.is_empty():
		var data: PackedByteArray = hot.to_byte_array()
		_rd.buffer_update(_spot_buffer, SPOT_BYTES, data.size(), data)
	var color: RID = buffers.get_color_layer(0)
	var depth: RID = buffers.get_depth_layer(0)
	var velocity: RID = buffers.get_velocity_layer(0)
	var blurred: RID = buffers.get_texture(CONTEXT, BUFFER)
	if not velocity.is_valid():
		return
	var constants := PackedFloat32Array()
	for column: Vector4 in [reprojection.x, reprojection.y, reprojection.z, reprojection.w]:
		constants.append_array([column.x, column.y, column.z, column.w])
	constants.append_array([size.x, size.y,
			factor * SHUTTER / clampf(frame_delta, 1.0 / 500.0, 0.1), MAX_LENGTH * factor])
	_pass(constants, 0, count, hot.size() / 8, color, depth, velocity, blurred, size)
	_pass(constants, 1, count, 0, blurred, depth, velocity, color, size)


func _pass(constants: PackedFloat32Array, mode: int, count: int, heat_count: int,
		from: RID, depth: RID, velocity: RID, to: RID, size: Vector2i) -> void:
	var bytes: PackedByteArray = constants.to_byte_array()
	bytes.append_array(PackedInt32Array([samples, mode, count, heat_count]).to_byte_array())
	bytes.append_array(PackedFloat32Array([time]).to_byte_array())
	var uniforms: Array[RDUniform] = [
		_uniform(0, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_linear, from]),
		_uniform(1, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, depth]),
		_uniform(2, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, [_sampler, velocity]),
		_uniform(3, RenderingDevice.UNIFORM_TYPE_IMAGE, [to]),
		_uniform(4, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, [_spot_buffer]),
	]
	var set_rid: RID = UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, set_rid, 0)
	_rd.compute_list_set_push_constant(list, bytes, bytes.size())
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()


# Lleva cada zona de aire caliente a la pantalla: UV, radio y profundidad.
func _project_heat(view_projection: Projection, projection: Projection) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for index: int in mini(heat.size(), MAX_HEAT):
		var point: Vector4 = heat[index]
		var clip: Vector4 = view_projection * Vector4(point.x, point.y, point.z, 1.0)
		if clip.w <= 0.5:
			continue
		result.append_array([clip.x / clip.w * 0.5 + 0.5, clip.y / clip.w * 0.5 + 0.5,
				heat_radius * absf(projection.y.y) * 0.5 / clip.w, clip.z / clip.w,
				point.w, 0.0, 0.0, 0.0])
	return result


static func _uniform(binding: int, type: RenderingDevice.UniformType,
		ids: Array[RID]) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.binding = binding
	uniform.uniform_type = type
	for id: RID in ids:
		uniform.add_id(id)
	return uniform
