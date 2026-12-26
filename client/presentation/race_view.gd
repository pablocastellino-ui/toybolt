extends Node3D
## Una carrera en pantalla: avanza la simulación y muestra su estado.

signal finished(rows: Array[Dictionary])
signal restart_requested
signal quit_requested

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const RaceEvents: GDScript = preload("res://presentation/race_events.gd")
const RaceVehicles: GDScript = preload("res://presentation/race_vehicles.gd")
const WorldProps: GDScript = preload("res://presentation/world_props.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const RaceHud: GDScript = preload("res://ui/race_hud.gd")
const PauseMenu: GDScript = preload("res://ui/pause_menu.gd")

## Cuánto hay que mantener la tecla para pedir la reaparición.
const RESPAWN_HOLD_SECONDS: float = 0.4
## Tiempo que se ve la llegada antes de poder pasar a los resultados.
const FINISH_PAUSE_TICKS: int = 90

var options: RaceOptions
var audio: AudioDirector
var simulation: RaceSimulation

var _track: TrackDefinition
var _world: SimWorld
var _camera: ChaseCamera
var _vehicles: RaceVehicles
var _props: WorldProps
var _effects: Effects
var _events: RaceEvents
var _hud: RaceHud
var _pause: PauseMenu
var _respawn_held: float = 0.0
var _done: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var node: TrackBuilder = TrackRegistry.scene(options.track_id).instantiate()
	add_child(node)
	_track = node.build()
	_world = node.create_world()
	node.add_lighting()
	simulation = RaceSimulation.new(options.create_config(), _world, _track)

	_vehicles = RaceVehicles.new()
	_vehicles.setup(simulation, options)
	add_child(_vehicles)
	_props = WorldProps.new()
	_props.setup(simulation)
	add_child(_props)
	_effects = Effects.new()
	add_child(_effects)
	_camera = ChaseCamera.new()
	add_child(_camera)
	_hud = RaceHud.new()
	_hud.setup(simulation, options, _camera)
	add_child(_hud)
	_pause = PauseMenu.new()
	_pause.audio = audio
	_pause.restart_requested.connect(restart_requested.emit)
	_pause.quit_requested.connect(quit_requested.emit)
	add_child(_pause)
	audio.start_engines(simulation.state.vehicles.size(), options.category)

	_events = RaceEvents.new(simulation, options, _effects, audio, _hud)
	_events.handle(simulation.start())
	_vehicles.update(1.0, 0.0)
	_camera.snap(_vehicles.player_transform(), options.category, _world)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_step(delta)
	if simulation.state.phase == RaceState.Phase.FINISHED:
		_finish()


func _process(delta: float) -> void:
	var weight: float = Engine.get_physics_interpolation_fraction()
	_vehicles.update(weight, delta)
	_props.update(delta)
	var player: VehicleState = simulation.state.vehicles[options.player_id()]
	_camera.follow(_vehicles.player_transform(), Input.is_action_pressed("look_back"), _world,
			delta)
	_hud.refresh(player, delta)
	_events.update(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pause.open()
	elif event.is_action_pressed("ui_accept") and can_skip():
		skip()


## Tras llegar, el jugador puede pasar a los resultados sin esperar al resto.
func can_skip() -> bool:
	var player: VehicleState = simulation.state.vehicles[options.player_id()]
	return not _done and player.is_finished() \
			and simulation.state.tick - player.finish_tick > FINISH_PAUSE_TICKS


## Completa la carrera sin mostrarla.
func skip() -> void:
	while simulation.state.phase != RaceState.Phase.FINISHED:
		simulation.step({})
	_finish()


func _step(delta: float) -> void:
	_vehicles.remember()
	var id: int = options.player_id()
	var vehicle: VehicleState = simulation.state.vehicles[id]
	var inputs: Dictionary[int, VehicleInput] = {id: _read_input(vehicle, delta)}
	_events.handle(simulation.step(inputs))


func _read_input(vehicle: VehicleState, delta: float) -> VehicleInput:
	if options.autopilot:
		var automatic: VehicleInput = PathFollower.drive(vehicle,
				simulation.config.tuning_for(vehicle.category),
				simulation.config.participants[vehicle.id].stats, _track)
		# Usa lo que lleva cada tanto, para ver los efectos.
		automatic.use_powerup = simulation.state.tick % 240 < 2
		return automatic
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


func _finish() -> void:
	_done = true
	var rows: Array[Dictionary] = []
	var order: Array[VehicleState] = simulation.state.vehicles.duplicate()
	order.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		return a.race_position < b.race_position)
	for vehicle: VehicleState in order:
		var stats: VehicleStats = simulation.config.participants[vehicle.id].stats
		var archetype: String = "balanced"
		for name: String in RaceOptions.RaceSetup.ARCHETYPES:
			if RaceOptions.RaceSetup.archetype(name) == stats:
				archetype = name
		var ticks: int = vehicle.finish_tick - simulation.config.countdown_ticks
		rows.append({
			"position": vehicle.race_position,
			"paint": options.paint_of(vehicle.id),
			"player": vehicle.id == options.player_id(),
			"archetype": RaceOptions.ARCHETYPE_NAMES[archetype],
			"seconds": ticks * SimClock.TICK_DELTA if vehicle.is_finished() else -1.0,
		})
	finished.emit.call_deferred(rows)
