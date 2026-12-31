extends SceneTree
## Cliente sin pantalla con predicción: entra, se marca listo y conduce sobre lo
## predicho. Al salir imprime un resumen JSON; código 0 si recibió el resultado.
## Argumentos tras "--": --host=H --port=N --archetype=0..3 --color=0..15 --timeout=S
## --contact=1 (conduce pegado a los demás para forzar choques)
## --cert=RUTA --ticket=BASE64 (entra a una partida con DTLS y pase)
## --category=ground|air|space, la preferida al entrar

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

## Pasos entre pulsaciones del botón de powerup y lo que dura cada una.
const PRESS_EVERY: int = 240
const PRESS_TICKS: int = 6

var _client: NetClient = NetClient.new()
var _predictor: NetPredictor = null
var _track: TrackDefinition
var _builder: TrackBuilder
var _world: SimWorld
var _contact: bool = false
var _rows: Array = []
var _reason: String = ""
var _timeout: float = 600.0
var _elapsed: float = 0.0
var _previous_usec: int = 0
var _margin_min: int = 127
var _margin_sum: int = 0
var _margin_count: int = 0
var _rtt_sum: float = 0.0
var _takeovers: int = 0


func _initialize() -> void:
	var options: Dictionary[String, String] = {"host": "127.0.0.1",
			"port": str(NetProtocol.DEFAULT_PORT), "archetype": "0", "color": "0",
			"timeout": "600", "contact": "0", "category": "ground", "cert": "", "ticket": ""}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not options.has(parts[0]):
			printerr("Argumento desconocido: %s" % argument)
			quit(2)
			return
		options[parts[0]] = parts[1]
	_timeout = options["timeout"].to_float()
	_contact = options["contact"] == "1"
	Engine.max_fps = 60
	_client.input_provider = _drive
	_client.race_started.connect(_on_race_started)
	_client.events_received.connect(func(events: Array[RaceEvent]) -> void:
		if _predictor != null:
			_predictor.add_server_events(events))
	_client.state_received.connect(_on_state)
	_client.result_received.connect(func(rows: Array[Dictionary]) -> void:
		_rows = rows
		_client.leave())
	_client.closed.connect(func(reason: String) -> void: _reason = reason)
	_client.connection_changed.connect(_on_connection_changed)
	if options["cert"].is_empty():
		_client.connect_to(options["host"], options["port"].to_int(),
				maxi(0, ["ground", "air", "space"].find(options["category"])) as VehicleState.Category,
				options["archetype"].to_int(),
				options["color"].to_int())
	else:
		_client.connect_to_match(options["host"], options["port"].to_int(),
				FileAccess.get_file_as_string(options["cert"]),
				Marshalls.base64_to_raw(options["ticket"]),
				options["archetype"].to_int(), options["color"].to_int())
	_previous_usec = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	var now: int = Time.get_ticks_usec()
	# Reloj real: el delta del motor se recorta cuando el equipo va cargado.
	var delta: float = (now - _previous_usec) / 1000000.0
	_previous_usec = now
	_elapsed += delta
	_client.update(delta)
	if _predictor != null:
		_predictor.update(delta)
		_predictor.pop_events()
	if _client.status != NetClient.Status.CLOSED and _elapsed < _timeout:
		return false
	_report()
	quit(0 if not _rows.is_empty() else 1)
	return true


func _on_connection_changed(online: bool) -> void:
	if not online:
		_takeovers += 1
		return
	if _track != null:
		return
	# La pista se carga antes de marcarse listo.
	var track: TrackBuilder = TrackRegistry.scene(_client.track_id).instantiate()
	root.add_child(track)
	_builder = track
	_track = track.build()
	_track.prepare()
	_world = track.create_world()
	await physics_frame
	await physics_frame
	_client.set_ready(true)


func _on_race_started(info: Dictionary) -> void:
	_builder.set_terrain(info["terrain"], info["category"] == VehicleState.Category.GROUND)
	_predictor = NetPredictor.new(_client, _world, _track)


func _on_state(_tick: int) -> void:
	if _client.margin != -128:
		_margin_min = mini(_margin_min, _client.margin)
		_margin_sum += _client.margin
		_margin_count += 1
	_rtt_sum += _client.rtt_msec


func _drive(tick: int) -> VehicleInput:
	if _predictor == null:
		return VehicleInput.new()
	_predictor.advance_to(tick - 1)
	var vehicle: VehicleState = _predictor.state.vehicles[_client.my_id]
	var input: VehicleInput = _drive_close(vehicle, tick) if _contact else _follow(vehicle, 0.0)
	input.use_powerup = tick % PRESS_EVERY < PRESS_TICKS
	# Como un jugador: reaparece si se salteó un punto de control.
	input.respawn = vehicle.checkpoint_missed
	return input


func _follow(vehicle: VehicleState, lateral: float, height: float = -1.0) -> VehicleInput:
	var config: RaceConfig = _predictor.config
	return PathFollower.drive(vehicle, config.tuning_for(vehicle.category),
			config.participants[vehicle.id].stats, _track, lateral, height)


# Apunta al rival más cercano, zigzaguea y, si va delante del grupo, afloja.
func _drive_close(vehicle: VehicleState, tick: int) -> VehicleInput:
	var nearest: VehicleState = null
	var best: float = 25.0
	var center := Vector3.ZERO
	var others: int = 0
	for other: VehicleState in _predictor.state.vehicles:
		if other.id == vehicle.id or other.is_finished():
			continue
		center += other.position
		others += 1
		var distance: float = other.position.distance_to(vehicle.position)
		if distance < best:
			best = distance
			nearest = other
	var lateral: float = sin(tick * 0.05 + vehicle.id) * 1.5
	var height: float = -1.0
	if nearest != null:
		var offset: float = _track.closest_offset_near(nearest.position, nearest.track_offset)
		var relative: Vector3 = nearest.position - _track.point_at(offset)
		lateral += clampf(relative.dot(_track.side_at(offset)),
				-_track.half_width * 0.6, _track.half_width * 0.6)
		if vehicle.category == VehicleState.Category.AIR:
			height = maxf(0.5, relative.y)
	var input: VehicleInput = _follow(vehicle, lateral, height)
	if others > 0:
		var ahead: float = (vehicle.position - center / others).dot(
				_track.direction_at(vehicle.track_offset))
		var speed: float = vehicle.linear_velocity.length()
		if ahead > 4.0 and speed > 16.0:
			input.throttle = 0.0
	return input


func _report() -> void:
	var finished: int = 0
	var own_finish: int = -1
	var own_bot: bool = true
	var checkpoints: int = 0
	for row: Dictionary in _rows:
		finished += int(row["finish_tick"] >= 0)
		if row["id"] == _client.my_id:
			own_finish = row["finish_tick"]
			own_bot = row["bot"]
			checkpoints = row["checkpoints"]
	var report: Dictionary = {
		"event": "client_report",
		"id": _client.my_id,
		"result": not _rows.is_empty(),
		"closed": _reason,
		"own_finish_tick": own_finish,
		"own_bot": own_bot,
		"own_checkpoints": checkpoints,
		"finished_vehicles": finished,
		"losses": _takeovers,
		"reconnections": _client.reconnections,
		"rtt_ms": snappedf(_rtt_sum / maxi(1, _client.states_received), 0.1),
		"margin_mean": snappedf(float(_margin_sum) / maxi(1, _margin_count), 0.1),
		"margin_min": _margin_min,
		"clock_jumps": _client.clock_jumps,
		"states_received": _client.states_received,
		"states_lost": _client.states_lost,
		"sent_bytes": _client.sent_bytes,
		"sent_packets": _client.sent_packets,
		"received_bytes": _client.received_bytes,
		"received_packets": _client.received_packets,
		"invalid_packets": _client.invalid_packets,
		"seconds": snappedf(_elapsed, 0.1),
	}
	if _predictor != null:
		report["predict"] = _predictor.stats.report()
	print(JSON.stringify(report, "", false))
