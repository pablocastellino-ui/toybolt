extends Node
## Mide el dibujo de una carrera fija y guarda capturas, para comparar cambios visuales (P5).
## Argumentos tras "--": --track=ID (una arena implica batalla) --mode=battle --out=CARPETA --seconds=N --shots=TICK,TICK --paint=N
## --no-terrain (sin terreno sorpresa) --quality=low|medium|high
## --category=ground|air|space --no-hud --tour (recorre el trazado sin seguir a un auto)
## --height=U (altura buscada del vehículo seguido, en aviones y naves)
## --view=X,Y,Z,X,Y,Z (cámara fija: posición y punto al que mira)
## --powerups (detiene la carrera, monta escenas con los powerups, las captura en --out y termina)

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

const RESOLUTION: Vector2i = Vector2i(1920, 1080)
## Los primeros fotogramas compilan sombreadores: no se miden.
const WARMUP_SECONDS: float = 2.0
const SEED: int = 7
## Pasos de carrera antes de detenerla para montar las escenas, contados desde la largada.
const STAGE_TICKS: int = 300
const LEVELS: Dictionary[String, GraphicsQuality.Level] = {
	"low": GraphicsQuality.Level.LOW, "medium": GraphicsQuality.Level.MEDIUM,
	"high": GraphicsQuality.Level.HIGH,
}

var _out: String = "user://bench"
var _seconds: float = 14.0
var _shots: Array[int] = []
var _race: RaceView
var _quality: String = "high"
var _hud: bool = true
var _tour: bool = false
var _height: float = 0.0
var _powerups: bool = false
var _staging: bool = false
var _view: PackedFloat64Array = PackedFloat64Array()
var _elapsed: float = 0.0
var _frame: PackedFloat32Array = PackedFloat32Array()
var _gpu: PackedFloat32Array = PackedFloat32Array()
var _cpu: PackedFloat32Array = PackedFloat32Array()
## Tiempo de los guiones por fotograma.
var _process_time: PackedFloat32Array = PackedFloat32Array()
var _draws: int = 0
var _triangles: int = 0


func _ready() -> void:
	var options: RaceOptions = RaceOptions.new()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--track="):
			if not options.choose_track(argument.trim_prefix("--track=")):
				push_warning("Pista desconocida: %s" % argument)
		elif argument == "--mode=battle":
			options.set_mode(RaceConfig.Mode.BATTLE)
		elif argument.begins_with("--seconds="):
			_seconds = argument.trim_prefix("--seconds=").to_float()
		elif argument.begins_with("--paint="):
			options.paint = argument.trim_prefix("--paint=").to_int()
		elif argument == "--category=air":
			options.category = VehicleState.Category.AIR
		elif argument == "--category=space":
			options.category = VehicleState.Category.SPACE
		elif argument.begins_with("--shots="):
			for value: String in argument.trim_prefix("--shots=").split(","):
				_shots.append(value.to_int())
		elif argument.begins_with("--quality="):
			_quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--height="):
			_height = argument.trim_prefix("--height=").to_float()
		elif argument == "--no-terrain":
			options.terrain = false
		elif argument == "--no-hud":
			_hud = false
		elif argument == "--powerups":
			_powerups = true
		elif argument == "--tour":
			_tour = true
		elif argument.begins_with("--view="):
			_view = argument.trim_prefix("--view=").split_floats(",")
		elif argument != "--bench":
			push_warning("Argumento desconocido: %s" % argument)
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = RESOLUTION
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	options.autopilot = true
	options.race_seed = SEED
	var audio: AudioDirector = AudioDirector.new()
	add_child(audio)
	_race = RaceView.new()
	_race.options = options
	_race.audio = audio
	add_child(_race)
	GraphicsQuality.apply(get_viewport(), LEVELS[_quality])
	if _tour:
		get_tree().call_group(&"track_ambience", &"start_tour")
	if _view.size() == 6:
		var camera: Camera3D = Camera3D.new()
		add_child(camera)
		camera.look_at_from_position(Vector3(_view[0], _view[1], _view[2]),
				Vector3(_view[3], _view[4], _view[5]))
		camera.make_current()
	elif not _view.is_empty():
		push_warning("--view necesita seis números")
	if not _hud:
		for layer: Node in _race.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).hide()


func _process(delta: float) -> void:
	if _powerups:
		if not _staging and _race.source.state.tick \
				>= _race.source.config.countdown_ticks + STAGE_TICKS:
			_staging = true
			_stage()
		return
	_elapsed += delta
	if _height > 0.0:
		_race.source.state.vehicles[_race.source.player_id].flight_height = _height
	if _elapsed > WARMUP_SECONDS:
		var viewport: RID = get_viewport().get_viewport_rid()
		_frame.append(delta * 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		_process_time.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		_draws = maxi(_draws, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_triangles = maxi(_triangles, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if not _shots.is_empty() and _race.source.state.tick >= _shots[0]:
		_capture(_shots.pop_front())
	if _elapsed > _seconds and _shots.is_empty():
		_report()


## Las armas sobre un estado fijo: solo cambia lo que se dibuja.
func _stage() -> void:
	_race.set_physics_process(false)
	var source: RaceSource = _race.source
	var state: RaceState = source.state
	var player: VehicleState = state.vehicles[source.player_id]
	var rivals: Array[VehicleState] = []
	for vehicle: VehicleState in state.vehicles:
		vehicle.inventory.clear()
		if vehicle != player:
			rivals.append(vehicle)
	var start: float = player.track_offset
	state.missiles.clear()
	state.hazards.clear()

	# Bengalas, blindaje, pulso, propulsor, obús, bomba, trazadora, minas y napalm.
	_park(player, start, 0.0)
	_park(rivals[0], start + 20.0, -3.0)
	_park(rivals[1], start + 17.0, 4.5)
	_park(rivals[2], start + 11.0, 4.0)
	_park(rivals[3], start + 9.0, -4.5)
	for index: int in range(4, rivals.size()):
		_park(rivals[index], start - 40.0 - index * 5.0, 0.0)
	rivals[0].flare_ticks = 600
	rivals[1].armor_ticks = 600
	_slow(rivals[2])
	for index: int in 4:
		_trap(&"mines", rivals[3].id, player.category, start + 5.0 + (index % 2) * 2.0,
				-3.0 + index * 1.3, 100)
	_trap(&"napalm", rivals[0].id, player.category, start + 14.0, 0.0, 100)
	_shot(900, &"cannon", _spot(player.category, start + 7.0, 2.0),
			source.track.direction_at(start + 7.0))
	_shot(902, &"machine_gun", _spot(player.category, start + 6.0, -1.0),
			source.track.direction_at(start + 6.0))
	_shot(903, &"airstrike", _spot(player.category, start + 13.0, -3.0) + Vector3.UP * 5.0,
			Vector3.DOWN)
	player.inventory = PackedInt32Array([_index_of(&"cannon"), _index_of(&"mines")])
	await _wait(1.5)
	_race._vehicles.jump(rivals[3].id)
	await _wait(0.1)
	await _save("01_armas")
	_race._vehicles.pulse(rivals[0].id)
	await _wait(0.2)
	await _save("02_pulso")

	# Blindaje y cohete propios, frenado por el pulso, y un misil que llega de frente.
	state.hazards.clear()
	state.missiles.clear()
	player.flare_ticks = 600
	player.turbo_ticks = 600
	player.armor_ticks = 600
	_slow(player)
	player.inventory = PackedInt32Array([_index_of(&"airstrike"), _index_of(&"emp")])
	var missile: MissileState = _shot(901, &"guided_missile",
			_spot(player.category, start + 16.0, 0.0), -source.track.direction_at(start + 16.0))
	missile.target_id = player.id
	missile.backward = true
	await _wait(0.8)
	await _save("03_blindaje_misil")

	# Explosiones de obús y bomba, chispas del blindaje y napalm de cerca.
	state.missiles.clear()
	player.flare_ticks = 0
	player.armor_ticks = 0
	player.slow_ticks = 0
	_trap(&"napalm", rivals[0].id, player.category, start + 8.0, 3.0, 200)
	await _wait(0.5)
	_race._events.handle([RaceEvent.new(state.tick, RaceEvent.Type.EXPLOSION, rivals[0].id,
			_spot(player.category, start + 14.0, -2.0), 0, -1, &"airstrike"),
			RaceEvent.new(state.tick, RaceEvent.Type.HIT_ABSORBED, player.id, player.position)])
	await _wait(0.12)
	await _save("04_explosion")
	get_tree().quit()


func _trap(id: StringName, owner_id: int, category: VehicleState.Category, offset: float,
		side: float, age: int) -> void:
	var patch := HazardPatch.new()
	patch.owner_id = owner_id
	patch.powerup = _index_of(id)
	patch.position = _spot(category, offset, side)
	patch.age_ticks = age
	_race.source.state.hazards.append(patch)


func _shot(number: int, id: StringName, at: Vector3, direction: Vector3) -> MissileState:
	var shot := MissileState.new()
	shot.id = number
	shot.owner_id = _race.source.player_id
	shot.powerup = _index_of(id)
	shot.position = at
	shot.direction = direction
	_race.source.state.missiles.append(shot)
	return shot


## Coloca un vehículo quieto a `side` unidades del centro de la pista.
func _park(vehicle: VehicleState, offset: float, side: float) -> void:
	vehicle.position = _spot(vehicle.category, offset, side)
	vehicle.rotation = Basis.looking_at(_race.source.track.direction_at(offset),
			Vector3.UP).get_rotation_quaternion()
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.track_offset = offset


func _spot(category: VehicleState.Category, offset: float, side: float) -> Vector3:
	var track: TrackDefinition = _race.source.track
	var tuning: VehicleTuning = _race.source.config.tuning_for(category)
	return track.point_at(offset) + track.side_at(offset) * side + Vector3.UP \
			* (tuning.spawn_heights[0] if category == VehicleState.Category.SPACE
			else tuning.ride_height)


func _slow(vehicle: VehicleState) -> void:
	vehicle.slow_ticks = 600
	vehicle.slow_factor = _race.source.config.powerups[
			_index_of(&"emp")].speed_factor


func _index_of(id: StringName) -> int:
	var powerups: Array[PowerupDef] = _race.source.config.powerups
	for index: int in powerups.size():
		if powerups[index].id == id:
			return index
	push_error("No está el powerup %s" % id)
	return 0


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(label + ".png"))


func _capture(tick: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("tick_%04d.png" % tick))


func _report() -> void:
	set_process(false)
	print(JSON.stringify({
		"resolution": "%dx%d" % [get_viewport().get_texture().get_width(),
				get_viewport().get_texture().get_height()],
		"quality": _quality,
		"gpu": RenderingServer.get_video_adapter_name(),
		"frames": _frame.size(),
		"frame_ms": _summary(_frame),
		"render_gpu_ms": _summary(_gpu),
		"render_cpu_ms": _summary(_cpu),
		"process_ms": _summary(_process_time),
		"draw_calls_max": _draws,
		"triangles_max": _triangles,
		"video_mb": snappedf(Performance.get_monitor(
				Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
	}))
	get_tree().quit()


static func _summary(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return {
		"p50": snappedf(sorted[sorted.size() / 2], 0.01),
		"p99": snappedf(sorted[int((sorted.size() - 1) * 0.99)], 0.01),
	}
