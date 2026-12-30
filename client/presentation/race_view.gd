extends Node3D
## Una carrera en pantalla: avanza la simulación y muestra su estado.

signal finished(rows: Array[Dictionary])
signal restart_requested
signal quit_requested

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const LocalSource: GDScript = preload("res://presentation/local_source.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const RaceEvents: GDScript = preload("res://presentation/race_events.gd")
const RaceVehicles: GDScript = preload("res://presentation/race_vehicles.gd")
const WorldProps: GDScript = preload("res://presentation/world_props.gd")
const MovableViews: GDScript = preload("res://presentation/movable_views.gd")
const ReturnPath: GDScript = preload("res://presentation/return_path.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const KitchenAmbience: GDScript = preload("res://presentation/kitchen_ambience.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const RaceHud: GDScript = preload("res://ui/race_hud.gd")
const PauseMenu: GDScript = preload("res://ui/pause_menu.gd")

## Tiempo que se ve la llegada antes de poder pasar a los resultados.
const FINISH_PAUSE_TICKS: int = 90
## Tiempo por cuadro para completar la carrera sin congelar la imagen.
const SKIP_BUDGET_USEC: int = 12000
## Un salto más corto no levanta polvo.
const DUST_AIR_TIME: float = 0.25

var options: RaceOptions
var audio: AudioDirector
## Opciones gráficas del jugador. Si no se indican, las de fábrica: no se lee el archivo.
var settings: GraphicsSettings
## Carrera a mostrar. Si no se indica, se arma una local con las opciones.
var source: RaceSource

var _camera: ChaseCamera
var _vehicles: RaceVehicles
var _props: WorldProps
var _movables: MovableViews
var _return_path: ReturnPath
var _effects: Effects
var _events: RaceEvents
var _hud: RaceHud
var _pause: PauseMenu
var _done: bool = false
var _skipping: bool = false


func _ready() -> void:
	if source == null:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		var node: TrackBuilder = TrackRegistry.scene(options.track_id).instantiate()
		add_child(node)
		var definition: TrackDefinition = node.build()
		var world: SimWorld = node.create_world()
		node.add_lighting()
		source = LocalSource.new(options, world, definition)

	if settings == null:
		settings = GraphicsSettings.new()
	settings.apply(get_viewport())
	_vehicles = RaceVehicles.new()
	_vehicles.setup(source)
	add_child(_vehicles)
	_props = WorldProps.new()
	_props.setup(source)
	add_child(_props)
	_movables = MovableViews.new()
	_movables.setup(source)
	add_child(_movables)
	_return_path = ReturnPath.new()
	_return_path.setup(source.track, source.world)
	add_child(_return_path)
	_effects = Effects.new()
	add_child(_effects)
	_effects.flash_strength = settings.flashes_percent / 100.0
	_vehicles.effects = _effects
	_camera = _create_camera()
	add_child(_camera)
	_vehicles.scale_numbers(_camera.fov)
	_hud = RaceHud.new()
	_hud.setup(source, _camera)
	add_child(_hud)
	_pause = PauseMenu.new()
	_pause.audio = audio
	_pause.settings = settings
	_pause.settings_changed.connect(_apply_settings)
	_pause.online = source.online
	_pause.restart_requested.connect(restart_requested.emit)
	_pause.quit_requested.connect(quit_requested.emit)
	add_child(_pause)
	audio.start_engines(source.state.vehicles.size(), source.category)

	_events = RaceEvents.new(source, _effects, audio, _hud)
	_events.vehicles = _vehicles
	_events.handle(source.start())
	_vehicles.update(1.0, 0.0)
	_connect_ambience()
	_camera.snap(_vehicles.player_transform(), source.category, source.world)


# La pista pide la cámara macro en su ambiente; vale para las tres categorías.
func _create_camera() -> ChaseCamera:
	var ambience := get_tree().get_first_node_in_group(KitchenAmbience.GROUP) as KitchenAmbience
	if ambience != null and ambience.macro_camera:
		return DieCastMacroCamera.new()
	return ChaseCamera.new()


# En línea la pista la crea la sesión: se busca por grupo. No todas las pistas tienen.
func _connect_ambience() -> void:
	var ambience := get_tree().get_first_node_in_group(KitchenAmbience.GROUP) as KitchenAmbience
	if ambience == null or source.category != VehicleState.Category.GROUND:
		return
	var views: Array[Node3D] = _vehicles.views()
	for index: int in views.size():
		ambience.track_vehicle(views[index], index == source.player_id)
	ambience.jump_finished.connect(_on_jump_finished)


func _on_jump_finished(vehicle: Node3D, air_time: float, _distance: float) -> void:
	if air_time < DUST_AIR_TIME or not vehicle.visible:
		return
	var floor_y: float = vehicle.global_position.y \
			- Effects.GROUND_OFFSET * vehicle.global_basis.get_scale().y
	_effects.landing(Vector3(vehicle.global_position.x, floor_y, vehicle.global_position.z), floor_y)


func _apply_settings() -> void:
	settings.apply(get_viewport())
	_effects.flash_strength = settings.flashes_percent / 100.0


func _physics_process(_delta: float) -> void:
	if _done or _skipping or source.online:
		return
	_events.handle(source.physics_step())
	if source.state.phase == RaceState.Phase.FINISHED:
		_finish()


func _process(delta: float) -> void:
	if source.online:
		source.muted = _pause.visible
		_events.handle(source.frame(delta))
	elif _skipping:
		_advance_skip()
	_vehicles.update(source.weight(), delta)
	_props.update(delta)
	_movables.update(source.weight())
	var player: VehicleState = source.state.vehicles[source.player_id]
	_return_path.update(player, _vehicles.player_transform().origin, delta)
	_camera.follow(_vehicles.player_transform(), Input.is_action_pressed("look_back"),
			source.world, delta, player.linear_velocity.length(), _vehicles.player_size(),
			source.category)
	_hud.refresh(player, delta)
	_events.update(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pause.open()
	elif event.is_action_pressed("ui_accept") and can_skip():
		skip()


## Tras llegar, el jugador puede pasar a los resultados sin esperar al resto. En
## línea los resultados los envía el servidor.
func can_skip() -> bool:
	var player: VehicleState = source.state.vehicles[source.player_id]
	return not _done and not _skipping and not source.online and player.is_finished() \
			and source.state.tick - player.finish_tick > FINISH_PAUSE_TICKS


## Completa la carrera a toda velocidad, repartida entre cuadros.
func skip() -> void:
	_skipping = true
	_hud.skipping = true


func _advance_skip() -> void:
	if _done:
		return
	var limit: int = Time.get_ticks_usec() + SKIP_BUDGET_USEC
	while source.state.phase != RaceState.Phase.FINISHED and Time.get_ticks_usec() < limit:
		source.physics_step()
	if source.state.phase == RaceState.Phase.FINISHED:
		_finish()


func _finish() -> void:
	_done = true
	var rows: Array[Dictionary] = []
	var order: Array[VehicleState] = source.state.vehicles.duplicate()
	order.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		return a.race_position < b.race_position)
	for vehicle: VehicleState in order:
		var stats: VehicleStats = source.config.participants[vehicle.id].stats
		var ticks: int = vehicle.finish_tick - source.config.countdown_ticks
		rows.append({
			"position": vehicle.race_position,
			"paint": source.paint_of(vehicle.id),
			"player": vehicle.id == source.player_id,
			"vehicle": VehicleModels.vehicle_name(vehicle.category,
					RaceOptions.RaceSetup.archetype_index(stats)),
			"seconds": ticks * SimClock.TICK_DELTA if vehicle.is_finished() else -1.0,
		})
	finished.emit.call_deferred(rows)
