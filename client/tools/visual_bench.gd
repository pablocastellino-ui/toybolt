extends Node
## Mide el dibujo de una carrera fija y guarda capturas, para comparar cambios visuales (P5).
## Argumentos tras "--": --track=ID --out=CARPETA --seconds=N --shots=TICK,TICK --paint=N
## --quality=low|medium|high --category=ground|air|space --no-hud --tour (recorre el trazado sin seguir a un auto)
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
var _powerups: bool = false
var _staging: bool = false
var _view: PackedFloat64Array = PackedFloat64Array()
var _elapsed: float = 0.0
var _frame: PackedFloat32Array = PackedFloat32Array()
var _gpu: PackedFloat32Array = PackedFloat32Array()
var _cpu: PackedFloat32Array = PackedFloat32Array()
var _draws: int = 0
var _triangles: int = 0


func _ready() -> void:
	var options: RaceOptions = RaceOptions.new()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--track="):
			options.track_id = argument.trim_prefix("--track=")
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
	if _elapsed > WARMUP_SECONDS:
		var viewport: RID = get_viewport().get_viewport_rid()
		_frame.append(delta * 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		_draws = maxi(_draws, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_triangles = maxi(_triangles, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if not _shots.is_empty() and _race.source.state.tick >= _shots[0]:
		_capture(_shots.pop_front())
	if _elapsed > _seconds and _shots.is_empty():
		_report()


## Los seis powerups y el misil hacia atrás sobre un estado fijo: solo cambia lo que se dibuja.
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
	state.glues.clear()

	# Todos juntos: imán, gigante, reloj, resorte, banda y canicas.
	_park(player, start, 0.0)
	_park(rivals[0], start + 20.0, -3.0)
	_park(rivals[1], start + 17.0, 4.5)
	_park(rivals[2], start + 9.0, 5.0)
	_park(rivals[3], start + 8.0, -5.0)
	for index: int in range(4, rivals.size()):
		_park(rivals[index], start - 40.0 - index * 5.0, 0.0)
	rivals[0].magnet_ticks = 600
	rivals[1].giant_ticks = 600
	_clock(rivals[2])
	for index: int in 6:
		var patch := GluePatch.new()
		patch.owner_id = rivals[3].id
		patch.powerup = _index_of(&"marbles")
		patch.position = _spot(player.category, start + 5.0 + index * 0.9,
				-1.6 + (index % 2) * 1.6 + index * 0.25)
		state.glues.append(patch)
	var band := MissileState.new()
	band.id = 900
	band.powerup = _index_of(&"rubber_band")
	band.position = _spot(player.category, start + 6.0, 2.2)
	band.direction = source.track.direction_at(start + 6.0)
	state.missiles.append(band)
	player.inventory = PackedInt32Array([_index_of(&"rubber_band"), _index_of(&"marbles")])
	await _wait(1.5)
	_race._vehicles.spring(rivals[3].id)
	await _wait(0.14)
	await _save("01_todos")

	# Imán y pila a la vez, el propio frenado por el reloj y un misil que llega de frente.
	state.glues.clear()
	state.missiles.clear()
	player.magnet_ticks = 600
	player.turbo_ticks = 600
	_clock(player)
	player.inventory = PackedInt32Array([_index_of(&"magnet"), _index_of(&"kitchen_timer")])
	var missile := MissileState.new()
	missile.id = 901
	missile.powerup = _index_of(&"cork_missile")
	missile.target_id = player.id
	missile.backward = true
	missile.position = _spot(player.category, start + 22.0, 0.0)
	missile.direction = -source.track.direction_at(start + 22.0)
	state.missiles.append(missile)
	await _wait(0.8)
	_race._events.handle([RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_DEFLECTED, player.id,
			_spot(player.category, start + 5.0, 2.0), 901, rivals[0].id)])
	await _wait(0.07)
	await _save("02_iman_reloj_misil")

	# El propio gigante, con la cámara alejada.
	state.missiles.clear()
	player.magnet_ticks = 0
	player.turbo_ticks = 0
	player.slow_ticks = 0
	player.giant_ticks = 600
	player.bubble_ticks = 600
	rivals[1].giant_ticks = 0
	player.inventory = PackedInt32Array([_index_of(&"giant"), _index_of(&"spring")])
	await _wait(1.5)
	await _save("03_gigante_propio")

	# El resorte del jugador.
	player.giant_ticks = 0
	player.bubble_ticks = 0
	await _wait(1.0)
	_race._vehicles.spring(player.id)
	player.position.y += 3.0
	await _wait(0.16)
	await _save("04_resorte")
	get_tree().quit()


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
			* (tuning.flight_height if category == VehicleState.Category.SPACE
			else tuning.ride_height)


func _clock(vehicle: VehicleState) -> void:
	vehicle.slow_ticks = 600
	vehicle.slow_factor = _race.source.config.powerups[
			_index_of(&"kitchen_timer")].speed_factor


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
