extends SubViewport
## Vehículo quieto en tres cuartos de frente, sin fondo, para el menú. Usa el cielo y las luces
## del preset "Estudio" de la vitrina.

const Showcase: GDScript = preload("res://presentation/vehicle_showcase.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")

const LIGHT_PRESET: String = "Estudio"
const YAW: float = 142.0
const PITCH: float = 14.0
## Vaivén (grados a cada lado) y su rapidez (rad/s).
const SWAY: float = 3.0
const SWAY_SPEED: float = 0.5
## Parte del cuadro que puede ocupar el vehículo.
const FILL: float = 1.0
## Puntos de cada malla que se miden para encuadrar.
const FIT_POINTS: int = 3000

## El shader de las luces sin dispersión, que un visor transparente no admite.
static var _flat_lamp: Shader = null

var _vehicle: VehicleView
var _camera: Camera3D
var _target: Vector3 = Vector3.ZERO
var _distance: float = 8.5
var _time: float = 0.0


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_build_lights()
	_camera = Camera3D.new()
	_camera.fov = Showcase.CAMERA_FOV
	add_child(_camera)


func _process(delta: float) -> void:
	_time += delta
	if _vehicle == null:
		return
	_vehicle.animate(0.0, 0.0, false, delta)
	_aim(YAW + sin(_time * SWAY_SPEED) * SWAY)


## Reemplaza el vehículo. El visor tiene que estar en el árbol.
func show_vehicle(category: VehicleState.Category, archetype: int, paint: int) -> void:
	if _vehicle != null:
		remove_child(_vehicle)
		_vehicle.queue_free()
	_vehicle = VehicleView.new()
	_vehicle.category = category
	_vehicle.archetype = archetype
	_vehicle.paint = paint as ToyPalette.Paint
	add_child(_vehicle)
	_flatten_lamps()
	# En vuelo, con la leve inclinación de la vitrina y sin soporte.
	if category != VehicleState.Category.GROUND:
		_vehicle.rotation_degrees = Showcase.PLANE_TILT_DEGREES
	_vehicle.animate(0.0, 0.0, false, 0.0)
	_frame()
	_aim(YAW)


# Cada modelo tiene sus propios materiales: cambiarlos aquí no toca los de la carrera.
func _flatten_lamps() -> void:
	if _flat_lamp == null:
		_flat_lamp = Shader.new()
		_flat_lamp.code = ToyModel.LAMP_SHADER.code.replace("SSS_STRENGTH = scattering;", "") \
				.replace("#include \"", "#include \"res://presentation/")
	for node: Node in _vehicle.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface: int in mesh.get_surface_override_material_count():
			var material := mesh.get_surface_override_material(surface) as ShaderMaterial
			if material != null and material.shader == ToyModel.LAMP_SHADER:
				material.shader = _flat_lamp


func _direction(yaw: float) -> Vector3:
	var turn: float = deg_to_rad(yaw)
	var pitch: float = deg_to_rad(PITCH)
	return Vector3(sin(turn) * cos(pitch), sin(pitch), cos(turn) * cos(pitch))


func _aim(yaw: float) -> void:
	_camera.position = _target + _direction(yaw) * _distance
	_camera.look_at(_target)


# Cada vehículo tiene otro tamaño: se centra y se aleja lo justo para que entre entero,
# también en los extremos del vaivén.
func _frame() -> void:
	var points := PackedVector3Array()
	for node: Node in _vehicle.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		# Con los vértices el encuadre es justo; una muestra alcanza.
		var faces: PackedVector3Array = mesh.mesh.get_faces()
		for index: int in range(0, faces.size(), maxi(1, faces.size() / FIT_POINTS)):
			points.append(mesh.global_transform * faces[index])
	if points.is_empty():
		return
	var bounds := AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	var tan_v: float = tan(deg_to_rad(Showcase.CAMERA_FOV) * 0.5) * FILL
	var tan_h: float = tan_v * size.x / maxf(size.y, 1.0)
	var back: Vector3 = _direction(YAW)
	var right: Vector3 = Vector3.UP.cross(back).normalized()
	var up: Vector3 = back.cross(right)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for yaw: float in [YAW - SWAY, YAW, YAW + SWAY]:
		var z_axis: Vector3 = _direction(yaw)
		var x_axis: Vector3 = Vector3.UP.cross(z_axis).normalized()
		var y_axis: Vector3 = z_axis.cross(x_axis)
		for point: Vector3 in points:
			var offset: Vector3 = point - bounds.get_center()
			var depth: float = offset.dot(z_axis)
			var x: float = offset.dot(x_axis)
			var y: float = offset.dot(y_axis)
			low = low.min(Vector2(x - depth * tan_h, y - depth * tan_v))
			high = high.max(Vector2(x + depth * tan_h, y + depth * tan_v))
	_distance = maxf((high.x - low.x) / (2.0 * tan_h), (high.y - low.y) / (2.0 * tan_v))
	var shift: Vector2 = (high + low) * 0.5
	_target = bounds.get_center() + right * shift.x + up * shift.y


func _build_lights() -> void:
	var preset: Dictionary = {}
	for item: Dictionary in Showcase.PRESETS:
		if item["name"] == LIGHT_PRESET:
			preset = item
	var material := ShaderMaterial.new()
	material.shader = Showcase.SKY_SHADER
	var values: Dictionary = preset["sky"]
	for uniform: String in values:
		material.set_shader_parameter(uniform, values[uniform])
	var sky := Sky.new()
	sky.sky_material = material
	# El cielo no se dibuja: solo ilumina y se refleja.
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = preset["exposure"]
	environment.ssao_enabled = true
	environment.ssao_radius = 0.35
	environment.ssao_intensity = 2.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 1.05
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var angles: Vector2 = preset["key_angles"]
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-angles.y, angles.x, 0.0)
	key.light_color = preset["key_color"]
	key.light_energy = preset["key_energy"]
	key.light_specular = 0.0
	key.light_angular_distance = 1.5
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 40.0
	key.shadow_bias = 0.02
	key.shadow_normal_bias = 2.0
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = preset["fill_position"]
	fill.light_color = preset["fill_color"]
	fill.light_energy = preset["fill_energy"]
	fill.omni_range = 16.0
	fill.light_size = 0.8
	fill.light_specular = 0.0
	fill.shadow_enabled = true
	add_child(fill)
