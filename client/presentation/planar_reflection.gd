extends Node3D
## Reflejo plano de una superficie horizontal (el agua): una segunda cámara, espejo de la
## activa, dibuja en un SubViewport que lee planar_reflection.gdshader. Se agrega como hijo
## de la malla reflectante o se le indica con `surface`.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const SHADER: Shader = preload("res://presentation/planar_reflection.gdshader")

const GROUP: StringName = &"planar_reflection"
## El plano cercano de la cámara espejo queda apenas antes del agua: la rampa está pegada.
const NEAR_MARGIN: float = 0.05

@export var surface: MeshInstance3D
## Resolución respecto de la vista principal.
@export_range(0.5, 1.0) var resolution_scale: float = 1.0:
	set(value):
		resolution_scale = clampf(value, 0.5, 1.0)
		_resize()
## Capas que entran en el reflejo; la 18 (agua y lo que está debajo) nunca entra.
@export_flags_3d_render var reflection_mask: int = 0xFFFFF & ~TrackBuilder.NO_REFLECTION_LAYER
@export_range(0.0, 2.0) var reflection_intensity: float = 1.0

var _enabled: bool = true
var _viewport: SubViewport
var _camera: Camera3D
var _notifier: VisibleOnScreenNotifier3D
var _material: ShaderMaterial
var _environment_source: Environment


## Material del agua con su mapa de ondas, que se crea aquí: no hay textura en disco.
static func make_material() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var waves := NoiseTexture2D.new()
	waves.noise = noise
	waves.width = 256
	waves.height = 256
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 4.0
	waves.generate_mipmaps = true
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"normal_map", waves)
	return material


## Cámara reflejada en el plano. La reflexión sola tiene determinante -1: se niega además el
## eje Y, y por eso el sombreador lee la imagen con V invertida.
static func mirror_transform(camera: Transform3D, point: Vector3, normal: Vector3) -> Transform3D:
	var basis := Basis(camera.basis.x.bounce(normal), -camera.basis.y.bounce(normal),
			camera.basis.z.bounce(normal))
	var origin: Vector3 = camera.origin - normal * 2.0 * (camera.origin - point).dot(normal)
	return Transform3D(basis, origin)


func _ready() -> void:
	if surface == null:
		surface = get_parent() as MeshInstance3D
	if surface == null or surface.mesh == null:
		push_warning("planar_reflection: sin malla reflectante")
		set_process(false)
		return
	add_to_group(GROUP)
	# Después de las cámaras de carrera y de recorrido; también en pausa.
	process_priority = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	surface.layers = TrackBuilder.NO_REFLECTION_LAYER
	_material = surface.material_override as ShaderMaterial
	if _material == null or _material.shader != SHADER:
		_material = make_material()
		surface.material_override = _material

	_viewport = SubViewport.new()
	_viewport.use_hdr_2d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_viewport.positional_shadow_atlas_size = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_viewport.add_child(_camera)
	_camera.current = true

	_notifier = VisibleOnScreenNotifier3D.new()
	_notifier.aabb = surface.mesh.get_aabb().grow(0.1)
	# En la capa excluida: la cámara espejo no lo mantiene encendido.
	_notifier.layers = TrackBuilder.NO_REFLECTION_LAYER
	add_child(_notifier)
	_notifier.global_transform = surface.global_transform

	_material.set_shader_parameter(&"reflection_tex", _viewport.get_texture())
	get_viewport().size_changed.connect(_resize)
	set_quality(GraphicsQuality.PLANAR_SCALE[GraphicsQuality.current])


## 0 apaga el reflejo plano: quedan los de las sondas y el cielo.
func set_quality(scale: float) -> void:
	_enabled = scale > 0.0
	if _enabled:
		resolution_scale = scale
	if not _enabled and _viewport != null:
		_show(false)


func _process(_delta: float) -> void:
	var main: Camera3D = get_viewport().get_camera_3d()
	if not _enabled or main == null:
		_show(false)
		return
	var box: AABB = surface.mesh.get_aabb()
	var placement: Transform3D = surface.global_transform
	var normal: Vector3 = placement.basis.y.normalized()
	var point: Vector3 = placement * Vector3(box.get_center().x, box.end.y, box.get_center().z)
	var view: Transform3D = main.global_transform.orthonormalized()
	if (view.origin - point).dot(normal) <= 0.0:
		_show(false)
		return
	_show(true)
	if not _notifier.is_on_screen():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_resize()
	_sync_environment()
	_camera.global_transform = mirror_transform(view, point, normal)
	_camera.fov = main.fov
	_camera.size = main.size
	_camera.projection = main.projection
	_camera.keep_aspect = main.keep_aspect
	_camera.h_offset = main.h_offset
	_camera.v_offset = -main.v_offset
	# Sin plano cercano oblicuo: se corta a la profundidad del punto más cercano del agua.
	var nearest: float = INF
	var forward: Vector3 = -_camera.global_transform.basis.z
	for x: float in [box.position.x, box.end.x]:
		for z: float in [box.position.z, box.end.z]:
			var corner: Vector3 = placement * Vector3(x, box.end.y, z)
			nearest = minf(nearest, (corner - _camera.global_position).dot(forward))
	_camera.near = clampf(nearest - NEAR_MARGIN, main.near, main.far * 0.5)
	_camera.far = main.far
	_camera.cull_mask = reflection_mask & main.cull_mask \
			& ~(TrackBuilder.NO_REFLECTION_LAYER | TrackBuilder.REFLECTION_PROBE_LAYER)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _show(shown: bool) -> void:
	_material.set_shader_parameter(&"reflection_intensity",
			reflection_intensity if shown else 0.0)
	if not shown:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


# Tamaño de dibujo de la vista principal por la escala, par.
func _resize() -> void:
	if _viewport == null or not is_inside_tree():
		return
	var main: Viewport = get_viewport()
	# En píxeles reales: la textura de la ventana no sirve con el estiramiento 2D.
	var pixels: Vector2i = (main as Window).size if main is Window else (main as SubViewport).size
	var target: Vector2 = Vector2(pixels) * main.scaling_3d_scale * resolution_scale
	var size := Vector2i(maxi(roundi(target.x * 0.5) * 2, 2), maxi(roundi(target.y * 0.5) * 2, 2))
	if _viewport.size != size:
		_viewport.size = size


# Mismo fondo, cielo y ambiente, en lineal y sin efectos: los tonos se aplican una sola vez,
# en la vista principal.
func _sync_environment() -> void:
	var source: Environment = get_world_3d().environment
	if source == _environment_source:
		return
	_environment_source = source
	if source == null:
		_camera.environment = null
		return
	var copy := source.duplicate() as Environment
	copy.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	copy.tonemap_exposure = 1.0
	copy.tonemap_white = 1.0
	copy.glow_enabled = false
	copy.fog_enabled = false
	copy.volumetric_fog_enabled = false
	copy.ssr_enabled = false
	copy.ssao_enabled = false
	copy.ssil_enabled = false
	copy.adjustment_enabled = false
	_camera.environment = copy
