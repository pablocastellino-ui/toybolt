extends Node3D
## Prueba de manejo: un vehículo en la pista de prueba.
## Argumentos tras "--": --autopilot --category=ground|air|space

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const TestTrack: GDScript = preload("res://content/tracks/test_track.gd")
const TRACK_SCENE: PackedScene = preload("res://content/tracks/test_track.tscn")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const Hud: GDScript = preload("res://presentation/hud.gd")

## Cuánto hay que mantener la tecla para pedir la reaparición.
const RESPAWN_HOLD_SECONDS: float = 0.4
## Un salto mayor entre dos pasos es un teletransporte: no se interpola.
const TELEPORT_DISTANCE: float = 5.0
const FLOOR_COLOR: Color = Color(0.42, 0.56, 0.4)

var _track: TrackDefinition
var _world: SimWorld
var _simulation: RaceSimulation
var _category: VehicleState.Category = VehicleState.Category.GROUND
var _autopilot: bool = false
var _previous: VehicleState
var _respawn_held: float = 0.0
var _view: VehicleView
var _camera: ChaseCamera
var _hud: Hud


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--autopilot":
			_autopilot = true
		elif argument == "--category=air":
			_category = VehicleState.Category.AIR
		elif argument == "--category=space":
			_category = VehicleState.Category.SPACE
		elif argument not in ["--category=ground", "--drive-test"]:
			push_warning("Argumento desconocido: %s" % argument)

	var track: TestTrack = TRACK_SCENE.instantiate()
	add_child(track)
	_track = track.build()
	_world = track.create_world()
	_create_environment()
	_camera = ChaseCamera.new()
	add_child(_camera)
	_hud = Hud.new()
	add_child(_hud)
	_restart()


func _restart() -> void:
	var config: RaceConfig = RaceSetup.create(1, _category)
	# Prueba libre: sin límite práctico de tiempo.
	config.max_ticks = SimClock.seconds_to_ticks(36000.0)
	config.countdown_ticks = 0
	config.laps = 100000
	_simulation = RaceSimulation.new(config, _world, _track)
	_simulation.start()
	_previous = _simulation.state.vehicles[0].duplicate_state()
	if _view != null:
		_view.queue_free()
	_view = VehicleView.new()
	_view.category = _category
	_view.paint = ToyPalette.Paint.BLUE if _category == VehicleState.Category.AIR \
			else ToyPalette.Paint.RED
	add_child(_view)
	_update_view(1.0, 0.0)
	_camera.snap(_view.global_transform, _category, _world)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_vehicle"):
		_category = ((_category + 1) % VehicleState.Category.size()) as VehicleState.Category
		_restart()


func _physics_process(delta: float) -> void:
	var vehicle: VehicleState = _simulation.state.vehicles[0]
	_previous = vehicle.duplicate_state()
	var inputs: Dictionary[int, VehicleInput] = {0: _read_input(vehicle, delta)}
	_simulation.step(inputs)


func _process(delta: float) -> void:
	_update_view(Engine.get_physics_interpolation_fraction(), delta)
	_camera.follow(_view.global_transform, Input.is_action_pressed("look_back"), _world, delta)
	var vehicle: VehicleState = _simulation.state.vehicles[0]
	var height: float = vehicle.position.y \
			- _track.point_at(vehicle.track_offset).y
	_hud.show_state(vehicle, _simulation.config.tuning_for(_category), height, _autopilot)


func _read_input(vehicle: VehicleState, delta: float) -> VehicleInput:
	if _autopilot:
		return PathFollower.drive(vehicle, _simulation.config.tuning_for(_category),
				_simulation.config.participants[0].stats, _track)
	var input := VehicleInput.new()
	input.throttle = Input.get_action_strength("accelerate")
	input.brake = Input.get_action_strength("brake")
	input.steer = Input.get_axis("steer_left", "steer_right")
	input.pitch = Input.get_axis("pitch_down", "pitch_up")
	input.drift = Input.is_action_pressed("drift")
	input.use_powerup = Input.is_action_pressed("use_powerup")
	input.aim_back = Input.is_action_pressed("aim_back")
	var held_before: float = _respawn_held
	_respawn_held = _respawn_held + delta if Input.is_action_pressed("respawn") else 0.0
	# Una sola petición por pulsación, aunque se siga manteniendo.
	input.respawn = held_before < RESPAWN_HOLD_SECONDS \
			and _respawn_held >= RESPAWN_HOLD_SECONDS
	return input


func _update_view(weight: float, delta: float) -> void:
	var current: VehicleState = _simulation.state.vehicles[0]
	var from: VehicleState = _previous
	if from.position.distance_to(current.position) > TELEPORT_DISTANCE:
		from = current
	_view.global_transform = Transform3D(
			Basis(from.rotation.slerp(current.rotation, weight)),
			from.position.lerp(current.position, weight))
	var basis := Basis(current.rotation)
	_view.animate(current.linear_velocity.dot(-basis.z), current.angular_velocity.y,
			current.turbo_ticks > 0, delta)
	if _category == VehicleState.Category.SPACE:
		_view.set_dash(current.dash_ticks, _simulation.config.space_tuning.dash_cooldown_ticks)
		var at: Vector3 = _view.global_position
		var hit: SimHit = _world.raycast(at, at + Vector3.DOWN * 14.0)
		_view.set_floor(at.y - hit.position.y if hit.hit else -1.0)


func _create_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.74, 0.9)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	environment.ambient_light_energy = 0.55
	# El cielo no se ve: solo da reflejos al cromo y al plástico.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.ground_bottom_color = FLOOR_COLOR
	sky_material.ground_horizon_color = environment.background_color
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)
	# Piso de la habitación, bajo la pista (solo visual).
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(1200.0, 1200.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLOR
	floor_mesh.material = material
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.position.y = -0.6
	add_child(floor_node)
