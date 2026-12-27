extends Node3D
## Vitrina del auto, del avión o de la nave como miniatura de metal sobre una mesa, vista con lente macro.
## Argumentos tras "--": --category=ground|air|space --archetype=0..3 --turbo --paint=N --light=N --yaw=GRADOS --pitch=GRADOS --distance=N
## --integrity=N (muestra el daño) --shot=RUTA.png (sin interfaz ni movimiento; guarda la imagen y termina).

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const SKY_SHADER: Shader = preload("res://presentation/studio_sky.gdshader")
const WOOD_ALBEDO: Texture2D = preload("res://assets/kitchen/textures/wood_albedo.png")
const WOOD_NORMAL: Texture2D = preload("res://assets/kitchen/textures/wood_normal.png")
const WOOD_ORM: Texture2D = preload("res://assets/kitchen/textures/wood_orm.png")

const SHOT_SIZE: Vector2i = Vector2i(1600, 900)
const SHOT_FRAMES: int = 40
## Etapas de daño que recorre la tecla K.
const INTEGRITY_STEPS: Array[int] = [100, 60, 45, 30, 10]

## Suelo del vehículo respecto de su centro.
const TABLE_Y: float = -1.15
const TABLE_SIZE: float = 240.0
## Unidades de mundo que cubre una repetición de la textura.
const WOOD_TILE: float = 14.0
const WOOD_TINT: Color = Color("#A37C5A")

## La capa 2 es solo del auto, para dejarlo fuera de la sonda de reflejos.
const WORLD_LAYER: int = 1
const CAR_LAYER: int = 2

const TARGET: Vector3 = Vector3(0.0, -0.45, 0.0)
const CAMERA_FOV: float = 24.0
const PITCH_MIN: float = 4.0
const PITCH_MAX: float = 75.0
const DISTANCE_MIN: float = 5.5
const DISTANCE_MAX: float = 16.0
const ZOOM_STEP: float = 0.6
const DRAG_DEGREES_PER_PIXEL: float = 0.3
const PINCH_UNITS_PER_PIXEL: float = 0.015
## Rapidez del suavizado exponencial (1/s).
const SMOOTHING: float = 9.0
const IDLE_SECONDS: float = 3.0
const IDLE_SPIN_DEGREES: float = 6.0
const SWAY_DEGREES: Vector2 = Vector2(0.7, 0.35)
const SWAY_SPEED: Vector2 = Vector2(0.47, 0.31)

## Medio ancho y medio largo, para ubicar el plano de foco.
const HALF_EXTENT: Dictionary[VehicleState.Category, Vector2] = {
	VehicleState.Category.GROUND: Vector2(0.85, 1.65),
	VehicleState.Category.AIR: Vector2(2.2, 1.7),
	VehicleState.Category.SPACE: Vector2(1.2, 1.8),
}
## El avión y la nave se exhiben en un soporte, con una leve inclinación de vuelo.
const STAND_HEIGHT: float = 1.0
const PLANE_TILT_DEGREES: Vector3 = Vector3(5.0, 0.0, 6.0)
const PLANE_DISTANCE: float = 9.5
const DOF_AMOUNT: float = 0.13
const DOF_NEAR_TRANSITION: float = 2.0
const DOF_FAR_TRANSITION: float = 3.0

const LIGHT_FADE_SECONDS: float = 1.2
## Cada preset define el cielo (claves iguales a sus uniforms) y las luces.
const PRESETS: Array[Dictionary] = [
	{
		"name": "Mañana",
		"sky": {
			"ceiling_color": Color("#8A8078"), "wall_color": Color("#80705F"),
			"floor_color": Color("#4A3426"), "room_energy": 0.8,
			"window_angles": Vector2(50.0, 24.0), "window_size": Vector2(0.5, 0.4),
			"window_color": Color("#FFE2B8"), "window_energy": 2.2,
			"box_a_angles": Vector2(-135.0, 30.0), "box_a_size": Vector2(0.55, 0.14),
			"box_a_color": Color("#DCE6FF"), "box_a_energy": 1.1,
			"box_b_angles": Vector2(-40.0, 45.0), "box_b_size": Vector2(0.7, 0.16),
			"box_b_color": Color("#FFF2E0"), "box_b_energy": 0.9,
		},
		"key_angles": Vector2(50.0, 36.0), "key_color": Color("#FFDDB0"), "key_energy": 2.0,
		"fill_position": Vector3(-5.0, 2.0, -3.0), "fill_color": Color("#C8D8FF"),
		"fill_energy": 1.2, "exposure": 1.0,
	},
	{
		"name": "Estudio",
		"sky": {
			"ceiling_color": Color("#6C6C6E"), "wall_color": Color("#55534F"),
			"floor_color": Color("#2E2925"), "room_energy": 0.8,
			"window_angles": Vector2(-135.0, 30.0), "window_size": Vector2(0.3, 0.25),
			"window_color": Color("#E8EEFF"), "window_energy": 1.6,
			"box_a_angles": Vector2(52.0, 26.0), "box_a_size": Vector2(0.65, 0.22),
			"box_a_color": Color("#FFFFFF"), "box_a_energy": 1.7,
			"box_b_angles": Vector2(-42.0, 38.0), "box_b_size": Vector2(0.18, 0.55),
			"box_b_color": Color("#F4F6FF"), "box_b_energy": 1.5,
		},
		"key_angles": Vector2(60.0, 48.0), "key_color": Color("#FFF8F0"), "key_energy": 1.7,
		"fill_position": Vector3(-4.0, 3.0, 4.0), "fill_color": Color("#FFFFFF"),
		"fill_energy": 1.4, "exposure": 1.0,
	},
	{
		"name": "Velador",
		"sky": {
			"ceiling_color": Color("#43342A"), "wall_color": Color("#4A3628"),
			"floor_color": Color("#22160F"), "room_energy": 0.8,
			"window_angles": Vector2(-135.0, 28.0), "window_size": Vector2(0.35, 0.3),
			"window_color": Color("#4A5A80"), "window_energy": 1.4,
			"box_a_angles": Vector2(58.0, 16.0), "box_a_size": Vector2(0.28, 0.2),
			"box_a_color": Color("#FFB87B"), "box_a_energy": 2.2,
			"box_b_angles": Vector2(-40.0, 42.0), "box_b_size": Vector2(0.5, 0.1),
			"box_b_color": Color("#FFC794"), "box_b_energy": 0.9,
		},
		"key_angles": Vector2(65.0, 26.0), "key_color": Color("#FFC596"), "key_energy": 1.8,
		"fill_position": Vector3(-4.0, 2.5, -4.0), "fill_color": Color("#FFC08A"),
		"fill_energy": 1.3, "exposure": 1.0,
	},
]

const ARCHETYPE_COUNT: int = 4

var _category: VehicleState.Category = VehicleState.Category.GROUND
var _archetype: int = 0
var _turbo: bool = false
var _paint: int = ToyPalette.Paint.RED
var _light: int = 0
var _yaw: float = 140.0
var _pitch: float = 18.0
var _distance: float = 9.5
var _shot: String = ""
var _integrity: int = 100

var _smooth_yaw: float
var _smooth_pitch: float
var _smooth_distance: float
var _idle: float = 0.0
var _time: float = 0.0
var _frames: int = 0
var _dragging: bool = false
## Dedos apoyados en la pantalla: uno gira, dos acercan.
var _touches: Dictionary[int, Vector2] = {}

var _vehicle: VehicleView
var _stand: Node3D
var _target: Vector3 = TARGET
var _camera: Camera3D
var _attributes: CameraAttributesPractical
var _environment: Environment
var _sky_material: ShaderMaterial
var _key: DirectionalLight3D
var _fill: OmniLight3D
var _probe: ReflectionProbe
var _label: Label
var _fade: Tween
## Valores de luz aplicados; son el punto de partida de la próxima transición.
var _current: Dictionary


func _ready() -> void:
	_read_arguments()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	RenderingServer.camera_attributes_set_dof_blur_quality(
			RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_HEXAGON)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	_build_table()
	_build_environment()
	_build_lights()
	_build_camera()
	_spawn_vehicle()
	_apply_light(PRESETS[_light])
	_smooth_yaw = _yaw
	_smooth_pitch = _pitch
	_smooth_distance = _distance
	_update_camera(Vector2.ZERO)
	if _shot.is_empty():
		_build_label()
	else:
		get_window().mode = Window.MODE_WINDOWED
		get_window().size = SHOT_SIZE


func _process(delta: float) -> void:
	if not _shot.is_empty():
		_frames += 1
		if _frames == SHOT_FRAMES:
			_capture()
		return
	_time += delta
	_vehicle.set_integrity(_integrity, delta)
	_vehicle.animate(0.0, 0.0, _turbo, delta)
	if not _dragging:
		_idle += delta
		if _idle > IDLE_SECONDS:
			_yaw += IDLE_SPIN_DEGREES * delta
	var weight: float = 1.0 - exp(-SMOOTHING * delta)
	_smooth_yaw = lerpf(_smooth_yaw, _yaw, weight)
	_smooth_pitch = lerpf(_smooth_pitch, _pitch, weight)
	_smooth_distance = lerpf(_smooth_distance, _distance, weight)
	_update_camera(Vector2(sin(_time * SWAY_SPEED.x), sin(_time * SWAY_SPEED.y)) * SWAY_DEGREES)


func _unhandled_input(event: InputEvent) -> void:
	if not _shot.is_empty():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			_idle = 0.0
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-ZOOM_STEP)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(ZOOM_STEP)
	elif event is InputEventMouseMotion and _dragging and _touches.size() < 2:
		var motion: Vector2 = (event as InputEventMouseMotion).relative * DRAG_DEGREES_PER_PIXEL
		_yaw -= motion.x
		_pitch = clampf(_pitch + motion.y, PITCH_MIN, PITCH_MAX)
		_idle = 0.0
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		_idle = 0.0
	elif event is InputEventScreenDrag and _touches.size() == 2:
		# Un dedo ya llega como arrastre del mouse; dos se usan para acercar.
		var drag := event as InputEventScreenDrag
		var before: float = _touch_gap()
		_touches[drag.index] = drag.position
		_zoom((before - _touch_gap()) * PINCH_UNITS_PER_PIXEL)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_TAB:
				_toggle_category()
			KEY_V:
				_archetype = (_archetype + 1) % ARCHETYPE_COUNT
				_spawn_vehicle()
			KEY_K:
				_integrity = INTEGRITY_STEPS[(INTEGRITY_STEPS.find(_integrity) + 1)
						% INTEGRITY_STEPS.size()]
				_update_label()
			KEY_L:
				_next_light()
			KEY_LEFT:
				_change_paint(-1)
			KEY_RIGHT:
				_change_paint(1)


func _touch_gap() -> float:
	var points: Array[Vector2] = _touches.values()
	return points[0].distance_to(points[1])


func _read_arguments() -> void:
	for argument: String in OS.get_cmdline_user_args():
		var value: String = argument.get_slice("=", 1)
		if argument.begins_with("--category="):
			if value == "air":
				_category = VehicleState.Category.AIR
				_distance = PLANE_DISTANCE
			elif value == "space":
				_category = VehicleState.Category.SPACE
		elif argument.begins_with("--archetype="):
			_archetype = clampi(value.to_int(), 0, ARCHETYPE_COUNT - 1)
		elif argument == "--turbo":
			_turbo = true
		elif argument.begins_with("--paint="):
			_paint = clampi(value.to_int(), 0, ToyPalette.Paint.size() - 1)
		elif argument.begins_with("--light="):
			_light = clampi(value.to_int(), 0, PRESETS.size() - 1)
		elif argument.begins_with("--yaw="):
			_yaw = value.to_float()
		elif argument.begins_with("--pitch="):
			_pitch = clampf(value.to_float(), PITCH_MIN, PITCH_MAX)
		elif argument.begins_with("--distance="):
			_distance = clampf(value.to_float(), DISTANCE_MIN, DISTANCE_MAX)
		elif argument.begins_with("--integrity="):
			_integrity = clampi(value.to_int(), 0, 100)
		elif argument.begins_with("--shot="):
			_shot = argument.trim_prefix("--shot=")
		else:
			push_warning("Argumento desconocido: %s" % argument)


func _build_table() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = WOOD_ALBEDO
	material.albedo_color = WOOD_TINT
	material.normal_enabled = true
	material.normal_texture = WOOD_NORMAL
	material.ao_enabled = true
	material.ao_texture = WOOD_ORM
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness_texture = WOOD_ORM
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.clearcoat_enabled = true
	material.clearcoat = 0.25
	material.clearcoat_roughness = 0.3
	material.uv1_scale = Vector3.ONE * (TABLE_SIZE / WOOD_TILE)
	# Corre un nudo de la madera que parecía una sombra junto al auto.
	material.uv1_offset = Vector3(0.0, 0.45, 0.0)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * TABLE_SIZE
	mesh.material = material
	var table := MeshInstance3D.new()
	table.mesh = mesh
	table.position.y = TABLE_Y
	table.layers = WORLD_LAYER
	add_child(table)


func _build_environment() -> void:
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_material
	# Tiempo real: el cielo cambia durante las transiciones de luz.
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.3
	_environment.glow_hdr_threshold = 1.4
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_environment.ssao_enabled = true
	_environment.ssao_radius = 0.35
	_environment.ssao_intensity = 2.0
	_environment.ssr_enabled = true
	_environment.sdfgi_enabled = false
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = 1.05
	_environment.adjustment_saturation = 1.05
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)


func _build_lights() -> void:
	_key = DirectionalLight3D.new()
	_key.shadow_enabled = true
	_key.light_angular_distance = 1.5
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key.directional_shadow_max_distance = 25.0
	_key.shadow_bias = 0.02
	# Con penumbra ancha, un sesgo menor deja una trama de autosombra en las superficies.
	_key.shadow_normal_bias = 2.0
	# Los reflejos nítidos salen del cielo: el del sol quemaría la laca y el vidrio.
	_key.light_specular = 0.0
	# El disco del sol no se dibuja: la ventana del cielo ya representa la fuente.
	_key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_key)
	_fill = OmniLight3D.new()
	_fill.omni_range = 16.0
	_fill.light_size = 0.8
	# Sin brillo propio: en el vidrio se ve como un fogonazo. Los reflejos salen del cielo.
	_fill.light_specular = 0.0
	_fill.shadow_enabled = true
	add_child(_fill)
	_probe = ReflectionProbe.new()
	_probe.size = Vector3(40.0, 24.0, 40.0)
	# La captura sale desde el centro del auto.
	_probe.box_projection = true
	_probe.intensity = 0.8
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe.cull_mask = WORLD_LAYER
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_probe)


func _build_camera() -> void:
	_attributes = CameraAttributesPractical.new()
	_attributes.dof_blur_near_enabled = true
	_attributes.dof_blur_far_enabled = true
	_attributes.dof_blur_near_transition = DOF_NEAR_TRANSITION
	_attributes.dof_blur_far_transition = DOF_FAR_TRANSITION
	_attributes.dof_blur_amount = DOF_AMOUNT
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.near = 0.05
	_camera.far = 200.0
	_camera.attributes = _attributes
	add_child(_camera)
	_camera.make_current()


func _build_label() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24.0, 20.0)
	_label.add_theme_font_size_override(&"font_size", 20)
	_label.add_theme_color_override(&"font_outline_color", ToyPalette.INK)
	_label.add_theme_constant_override(&"outline_size", 6)
	layer.add_child(_label)
	_update_label()


func _update_label() -> void:
	if _label != null:
		_label.text = ("Arrastrar: girar   Rueda: zoom   L: luz (%s)   "
				+ "Tab: auto, avión o nave   V: vehículo   K: daño (integridad %d)   "
				+ "Izquierda/Derecha: color   Esc: salir") % [PRESETS[_light]["name"], _integrity]


func _spawn_vehicle() -> void:
	if _vehicle != null:
		_vehicle.queue_free()
	if _stand != null:
		_stand.queue_free()
		_stand = null
	_vehicle = VehicleView.new()
	_vehicle.category = _category
	_vehicle.archetype = _archetype
	_vehicle.paint = _paint as ToyPalette.Paint
	add_child(_vehicle)
	_vehicle.set_integrity(_integrity, 0.0, true)
	_vehicle.animate(0.0, 0.0, _turbo, 1.0 if _category == VehicleState.Category.SPACE else 0.0)
	_target = TARGET
	if _category != VehicleState.Category.GROUND:
		_vehicle.rotation_degrees = PLANE_TILT_DEGREES
		# El encastre de la panza queda justo en la punta del soporte.
		_vehicle.position = Vector3(0.0, TABLE_Y + STAND_HEIGHT, 0.0) \
				- _vehicle.basis * _vehicle.socket()
		_target = Vector3(0.0, _vehicle.position.y - 0.3, 0.0)
		_build_stand()
	if _category == VehicleState.Category.SPACE:
		# La sombra cae sobre la mesa.
		_vehicle.set_floor(_vehicle.position.y - TABLE_Y)
	for mesh: Node in _vehicle.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).layers = CAR_LAYER


## Base de metal pesado con aro pulido y varilla de acero.
func _build_stand() -> void:
	_stand = Node3D.new()
	add_child(_stand)
	var enamel: StandardMaterial3D = ToyPalette.plastic(ToyPalette.INK)
	enamel.clearcoat_enabled = true
	enamel.clearcoat = 1.0
	_stand_piece(0.62, 0.66, 0.09, 0.0, enamel)
	_stand_piece(0.585, 0.62, 0.025, 0.09, ToyPalette.chrome())
	_stand_piece(0.07, 0.11, 0.07, 0.115, ToyPalette.chrome())
	_stand_piece(0.03, 0.036, STAND_HEIGHT - 0.12, 0.15, ToyPalette.chrome())


func _stand_piece(top: float, bottom: float, height: float, base: float,
		material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 64
	mesh.rings = 1
	mesh.material = material
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position.y = TABLE_Y + base + height * 0.5
	piece.layers = CAR_LAYER
	_stand.add_child(piece)


func _toggle_category() -> void:
	_category = ((_category + 1) % VehicleState.Category.size()) as VehicleState.Category
	_spawn_vehicle()


func _change_paint(step: int) -> void:
	_paint = wrapi(_paint + step, 0, ToyPalette.Paint.size())
	_spawn_vehicle()


func _zoom(step: float) -> void:
	_distance = clampf(_distance + step, DISTANCE_MIN, DISTANCE_MAX)
	_idle = 0.0


func _update_camera(sway: Vector2) -> void:
	var yaw: float = deg_to_rad(_smooth_yaw + sway.x)
	var pitch: float = deg_to_rad(clampf(_smooth_pitch + sway.y, PITCH_MIN, PITCH_MAX))
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.position = _target + direction * _smooth_distance
	_camera.look_at(_target)
	# Media profundidad del vehículo visto desde este ángulo.
	var depth: float = (absf(sin(yaw)) * HALF_EXTENT[_category].x
			+ absf(cos(yaw)) * HALF_EXTENT[_category].y) * cos(pitch)
	_attributes.dof_blur_near_distance = maxf(_smooth_distance - depth - 0.3, 0.5)
	_attributes.dof_blur_far_distance = _smooth_distance + depth * 0.6


func _next_light() -> void:
	_light = (_light + 1) % PRESETS.size()
	_update_label()
	if _fade != null:
		_fade.kill()
	var from: Dictionary = _current.duplicate(true)
	# La sonda se actualiza en cada fotograma solo mientras cambia la luz.
	_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	_fade = create_tween()
	_fade.tween_method(
			func(weight: float) -> void: _apply_light(_blend(from, PRESETS[_light], weight)),
			0.0, 1.0, LIGHT_FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	_fade.tween_callback(func() -> void: _probe.update_mode = ReflectionProbe.UPDATE_ONCE)


static func _blend(from: Dictionary, to: Dictionary, weight: float) -> Dictionary:
	var result: Dictionary = {}
	for key: String in to:
		if to[key] is Dictionary:
			result[key] = _blend(from[key], to[key], weight)
		elif to[key] is String:
			result[key] = to[key]
		else:
			result[key] = lerp(from[key], to[key], weight)
	return result


func _apply_light(values: Dictionary) -> void:
	_current = values
	var sky: Dictionary = values["sky"]
	for uniform: String in sky:
		_sky_material.set_shader_parameter(uniform, sky[uniform])
	var angles: Vector2 = values["key_angles"]
	# La luz apunta por -Z: rotada así, llega desde el mismo azimut que la fuente del cielo.
	_key.rotation_degrees = Vector3(-angles.y, angles.x, 0.0)
	_key.light_color = values["key_color"]
	_key.light_energy = values["key_energy"]
	_fill.position = values["fill_position"]
	_fill.light_color = values["fill_color"]
	_fill.light_energy = values["fill_energy"]
	_environment.tonemap_exposure = values["exposure"]


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(_shot)
	if error != OK:
		push_error("No se pudo guardar %s: %s" % [_shot, error_string(error)])
	get_tree().quit(0 if error == OK else 1)
