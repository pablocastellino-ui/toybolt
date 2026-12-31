extends Node3D
## Una carrera o batalla en pantalla: avanza la simulación y muestra su estado.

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
const TerrainViews: GDScript = preload("res://presentation/terrain_views.gd")
const ReturnPath: GDScript = preload("res://presentation/return_path.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const SpeedEffects: GDScript = preload("res://presentation/speed_effects.gd")
const KitchenAmbience: GDScript = preload("res://presentation/kitchen_ambience.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const MouseStick: GDScript = preload("res://presentation/mouse_stick.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
const RaceHud: GDScript = preload("res://ui/race_hud.gd")
const PauseMenu: GDScript = preload("res://ui/pause_menu.gd")

## Tiempo que se ve la llegada antes de poder pasar a los resultados.
const FINISH_PAUSE_TICKS: int = 90
## Tiempo por cuadro para completar la carrera sin congelar la imagen.
const SKIP_BUDGET_USEC: int = 12000
## Un salto más corto no levanta polvo.
const DUST_AIR_TIME: float = 0.17
## Tras caer eliminado, tiempo mirando los restos antes de seguir a otro.
const WRECK_VIEW_TICKS: int = 120
## Lo que se ve el final de una batalla antes de los resultados.
const BATTLE_END_TICKS: int = 150

var options: RaceOptions
var audio: AudioDirector
## Opciones gráficas del jugador. Si no se indican, las de fábrica: no se lee el archivo.
var settings: GraphicsSettings
## Controles del jugador. Si no se indican, los de fábrica: no se lee el archivo.
var controls: ControlSettings
## Si el mouse está capturado para conducir.
var mouse_captured: bool = false
## Carrera a mostrar. Si no se indica, se arma una local con las opciones.
var source: RaceSource

var _camera: ChaseCamera
var _vehicles: RaceVehicles
var _props: WorldProps
var _movables: MovableViews
var _terrain: TerrainViews
var _return_path: ReturnPath
var _effects: Effects
var _speed: SpeedEffects
var _events: RaceEvents
var _hud: RaceHud
var _pause: PauseMenu
var _done: bool = false
var _skipping: bool = false
var _battle: bool = false
## Vehículo que mira el jugador eliminado; -1 mientras sigue al suyo.
var _spectated: int = -1
var _end_ticks: int = 0
var _stick: MouseStick
var _window_focused: bool = true


func _ready() -> void:
	if source == null:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		var node: TrackBuilder = TrackRegistry.scene(options.track_id).instantiate()
		add_child(node)
		var definition: TrackDefinition = node.build()
		var world: SimWorld = node.create_world()
		node.place_terrain(options.create_config())
		node.add_lighting()
		source = LocalSource.new(options, world, definition)

	_battle = source.config.is_battle()
	if settings == null:
		settings = GraphicsSettings.new()
	settings.apply(get_viewport())
	if controls == null:
		controls = ControlSettings.new()
	_stick = MouseStick.new(controls)
	_window_focused = DisplayServer.get_name() == "headless" or get_window().has_focus()
	_vehicles = RaceVehicles.new()
	_vehicles.setup(source)
	add_child(_vehicles)
	_props = WorldProps.new()
	_props.setup(source)
	add_child(_props)
	_movables = MovableViews.new()
	_movables.setup(source)
	add_child(_movables)
	# En la arena no hay recorrido al que volver.
	if not _battle:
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
	_speed = SpeedEffects.new()
	_speed.setup(source, _vehicles, _effects, _camera, audio)
	add_child(_speed)
	_apply_speed_setting()
	_terrain = TerrainViews.new()
	_terrain.setup(source, _vehicles, _effects, audio)
	add_child(_terrain)
	_hud = RaceHud.new()
	_hud.setup(source, _camera)
	_hud.controls = controls
	add_child(_hud)
	_pause = PauseMenu.new()
	_pause.audio = audio
	_pause.settings = settings
	_pause.controls = controls
	_pause.settings_changed.connect(_apply_settings)
	_pause.online = source.online
	_pause.restart_requested.connect(restart_requested.emit)
	_pause.quit_requested.connect(quit_requested.emit)
	add_child(_pause)
	audio.start_engines(source.state.vehicles.size(), source.category)

	_events = RaceEvents.new(source, _effects, audio, _hud)
	_events.vehicles = _vehicles
	if _battle:
		_props.capsule_appeared.connect(_events.capsule_appeared)
	_events.handle(source.start())
	_vehicles.update(1.0, 0.0)
	_connect_ambience()
	_camera.snap(_vehicles.player_transform(), source.category, source.world)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_window_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_window_focused = true
		NOTIFICATION_PAUSED:
			pass
		_:
			return
	# Con el árbol en pausa `_process` no corre: se suelta desde aquí.
	if is_node_ready():
		_update_mouse()


func _exit_tree() -> void:
	_set_mouse_captured(false)


## Si ahora mismo el jugador conduce con el mouse.
func wants_mouse() -> bool:
	if _done or _skipping or not _window_focused or not is_inside_tree() or get_tree().paused \
			or _pause.visible or (options != null and options.autopilot) \
			or source.state.phase == RaceState.Phase.FINISHED \
			or not controls.uses_mouse(source.category):
		return false
	var player: VehicleState = source.state.vehicles[source.player_id]
	if player.is_finished() or player.is_eliminated():
		return false
	return not get_tree().get_nodes_in_group(ChoiceDialog.GROUP).any(
			func(dialog: Node) -> bool: return (dialog as ChoiceDialog).holds_mouse())


func _update_mouse() -> void:
	_set_mouse_captured(wants_mouse())
	source.mouse_on_dialog = not mouse_captured and _is_mouse_on_dialog()


func _is_mouse_on_dialog() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	return hovered != null and get_tree().get_nodes_in_group(ChoiceDialog.GROUP).any(
			func(dialog: Node) -> bool: return dialog.is_ancestor_of(hovered))


func _set_mouse_captured(captured: bool) -> void:
	if captured == mouse_captured:
		return
	mouse_captured = captured
	_stick.reset()
	source.mouse_stick = _stick if captured else null
	_hud.show_stick(source.mouse_stick)
	if DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and mouse_captured:
		# Sin escalar con la ventana.
		_stick.add_motion(motion.screen_relative)


# Cámara macro en las pistas con escena propia; vale para las tres categorías. La de prueba
# no tiene ambiente y usa la trasera.
func _create_camera() -> ChaseCamera:
	if get_tree().get_first_node_in_group(KitchenAmbience.GROUP) != null:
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
	_apply_speed_setting()


func _apply_speed_setting() -> void:
	_speed.strength = settings.speed_effect_percent / 100.0
	_camera.strength = _speed.strength


func _physics_process(_delta: float) -> void:
	if _done or _skipping or source.online:
		return
	_events.handle(source.physics_step())
	if source.state.phase == RaceState.Phase.FINISHED:
		# La batalla termina con un desarme: se ve antes de pasar a los resultados.
		_end_ticks += 1
		if not _battle or _end_ticks > BATTLE_END_TICKS:
			_finish()
		elif _end_ticks == 1:
			_announce_end()


func _process(delta: float) -> void:
	if source.online:
		source.muted = _pause.visible
		_events.handle(source.frame(delta))
	elif _skipping:
		_advance_skip()
	_vehicles.update(source.weight(), delta)
	_props.update(delta)
	_movables.update(source.weight())
	_terrain.update(delta)
	var player: VehicleState = source.state.vehicles[source.player_id]
	if _return_path != null:
		_return_path.update(player, _vehicles.player_transform().origin, delta)
	if _battle:
		_update_spectator(player)
	var watched: VehicleState = player if _spectated < 0 else source.state.vehicles[_spectated]
	_speed.measure(source.weight(), delta)
	var fov: float = _camera.fov
	_camera.follow(_vehicles.followed_transform(),
			_spectated < 0 and Input.is_action_pressed("look_back"), source.world, delta,
			_speed.intensity(watched.id), watched.category, _speed.ground_factor(watched.id))
	# Los números se ven del mismo tamaño aunque el campo de visión cambie.
	if not is_equal_approx(fov, _camera.fov):
		_vehicles.scale_numbers(_camera.fov)
	_speed.update(watched.id, delta)
	_update_mouse()
	_hud.refresh(player, delta)
	_events.update(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pause.open()
		_update_mouse()
	elif event.is_action_pressed("ui_accept") and can_skip():
		skip()


# Eliminado, el jugador mira a quien lo desarmó y cambia de vehículo con izquierda y derecha.
func _update_spectator(player: VehicleState) -> void:
	if not player.is_eliminated() or source.state.tick - player.eliminated_tick < WRECK_VIEW_TICKS:
		return
	var next: int = _spectated
	if next < 0:
		next = _events.wrecker_id
	if next < 0 or source.state.vehicles[next].is_eliminated():
		next = _next_standing(player.id if next < 0 else next, 1)
	elif not _pause.visible:
		if Input.is_action_just_pressed("steer_left"):
			next = _next_standing(next, -1)
		elif Input.is_action_just_pressed("steer_right"):
			next = _next_standing(next, 1)
	if next < 0 or next == _spectated:
		return
	_spectated = next
	_vehicles.followed_id = next
	_speed.watch(next)
	_events.listener_id = next
	_hud.watched_id = next
	_vehicles.update(source.weight(), 0.0)
	_camera.snap(_vehicles.followed_transform(), source.state.vehicles[next].category,
			source.world)


# El siguiente en pie en el orden de los ids, hacia el lado pedido; -1 si no queda ninguno.
func _next_standing(from: int, step: int) -> int:
	var count: int = source.state.vehicles.size()
	for index: int in range(1, count + 1):
		var id: int = posmod(from + step * index, count)
		if not source.state.vehicles[id].is_eliminated():
			return id
	return -1


func _announce_end() -> void:
	var player: VehicleState = source.state.vehicles[source.player_id]
	if player.is_eliminated():
		_hud.announce("Fin de la batalla", 3.0)
		return
	_hud.announce("¡Ganaste la batalla!" if player.race_position == 1
			else "Fin de la batalla: puesto %d" % player.race_position, 3.0)
	audio.play("finish", AudioDirector.ALERTS)


## Tras llegar, el jugador puede pasar a los resultados sin esperar al resto. En
## línea los resultados los envía el servidor. En batalla, el eliminado que ya está mirando.
func can_skip() -> bool:
	var player: VehicleState = source.state.vehicles[source.player_id]
	if _done or _skipping or source.online:
		return false
	if _battle:
		return player.is_eliminated() \
				and source.state.tick - player.eliminated_tick >= WRECK_VIEW_TICKS
	return player.is_finished() and source.state.tick - player.finish_tick > FINISH_PAUSE_TICKS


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
		var row: Dictionary = {
			"position": vehicle.race_position,
			"paint": source.paint_of(vehicle.id),
			"player": vehicle.id == source.player_id,
			"vehicle": VehicleModels.vehicle_name(vehicle.category,
					RaceOptions.RaceSetup.archetype_index(stats)),
			"seconds": ticks * SimClock.TICK_DELTA if vehicle.is_finished() else -1.0,
		}
		if _battle:
			row["kills"] = vehicle.kills
			row["survived"] = (vehicle.eliminated_tick - source.config.countdown_ticks) \
					* SimClock.TICK_DELTA if vehicle.is_eliminated() else -1.0
		rows.append(row)
	finished.emit.call_deferred(rows)
