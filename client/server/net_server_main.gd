extends Node
## Servidor de carrera en red. Argumentos tras "--":
## --port=N --bind=DIRECCIÓN|* --track=ID --category=ground|air|space --participants=2..16
## --laps=N --min-players=N --once --seed=N
## Modo partida: --match --players=N, con TOYBOLT_MATCH_ID, TOYBOLT_TICKET_KEY,
## TOYBOLT_TLS_KEY y TOYBOLT_TLS_CERT en el entorno (ver backend/SOCIAL.md).
## Escribe un registro JSON por línea.

const EXIT_OK: int = 0
const EXIT_FAILED: int = 1
const EXIT_BAD_ARGUMENT: int = 2
const METRICS_SECONDS: float = 10.0
## Conexiones por encima de los lugares, para poder rechazar con motivo.
const MAX_PEERS: int = 32
## Duración de un paso a 60 Hz.
const SLOW_STEP_USEC: int = 16667

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

var _server: NetServer
var _transport: NetEnetTransport
var _port: int = NetProtocol.DEFAULT_PORT
var _bind: String = "127.0.0.1"
var _track_id: String = TrackRegistry.DEFAULT
const CATEGORIES: Dictionary[String, VehicleState.Category] = {
	"ground": VehicleState.Category.GROUND,
	"air": VehicleState.Category.AIR,
	"space": VehicleState.Category.SPACE,
}

var _category: VehicleState.Category = VehicleState.Category.GROUND
var _participants: int = RaceConfig.MAX_PARTICIPANTS
var _laps: int = 3
var _min_players: int = 1
var _once: bool = false
var _seed: int = 0
var _match: bool = false
var _players: int = 0
var _match_id: PackedByteArray = PackedByteArray()
var _ticket_key: PackedByteArray = PackedByteArray()
var _tls: TLSOptions = null

var _step_usec: PackedInt32Array = PackedInt32Array()
var _poll_usec: int = 0
var _metrics_elapsed: float = 0.0
var _late_reported: int = 0
var _missed_reported: int = 0


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	var errors: PackedStringArray = _parse_arguments(OS.get_cmdline_user_args())
	if _match:
		errors.append_array(_read_secrets())
	if not errors.is_empty():
		for error: String in errors:
			printerr(error)
		get_tree().quit(EXIT_BAD_ARGUMENT)
		return
	var track: TrackBuilder = TrackRegistry.scene(_track_id).instantiate()
	add_child(track)
	var definition: TrackDefinition = track.build()
	# Las consultas físicas necesitan que el árbol ya haya avanzado un paso.
	await get_tree().physics_frame
	_transport = NetEnetTransport.new()
	if not _transport.listen(_bind, _port, MAX_PEERS, _tls):
		printerr("No se puede escuchar en %s:%d" % [_bind, _port])
		get_tree().quit(EXIT_FAILED)
		return
	_server = NetServer.new(_transport, track.create_world(), definition)
	_server.builder = track
	_server.track_id = _track_id
	_server.category = _category
	_server.participants = _participants
	_server.laps = _laps
	_server.min_players = _min_players
	_server.once = _once
	_server.race_seed = _seed
	if _match:
		_server.open_match(_match_id, _ticket_key, _players)
	_server.logged.connect(_write)
	# Sin límite, el bucle headless ocuparía un núcleo entero.
	Engine.max_fps = 120
	Engine.physics_jitter_fix = 0.0
	get_tree().auto_accept_quit = false
	set_process(true)
	set_physics_process(true)
	_write("server_started", {"pid": OS.get_process_id(), "port": _port, "track": _track_id,
			"participants": _participants, "laps": _laps, "protocol": NetProtocol.VERSION})


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _server != null:
		_server.close()
		_stop()


func _process(delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	_server.poll()
	_poll_usec += Time.get_ticks_usec() - started
	_metrics_elapsed += delta
	if _metrics_elapsed >= METRICS_SECONDS:
		_write_metrics()


func _physics_process(_delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	_server.poll()
	_server.tick()
	# El paso incluye la atención de red hecha desde el anterior.
	_step_usec.append(Time.get_ticks_usec() - started + _poll_usec)
	_poll_usec = 0
	if _server.is_done():
		_stop()


func _stop() -> void:
	set_process(false)
	set_physics_process(false)
	_write_metrics()
	_write("server_stopped", {})
	get_tree().quit(EXIT_OK)


func _write_metrics() -> void:
	if _step_usec.is_empty():
		return
	var sorted: PackedInt32Array = _step_usec.duplicate()
	sorted.sort()
	var total: int = 0
	var slow: int = 0
	for value: int in sorted:
		total += value
		slow += int(value > SLOW_STEP_USEC)
	var stats: Dictionary = _transport.pop_stats()
	var seconds: float = maxf(_metrics_elapsed, 0.001)
	_write("metrics", {
		"seconds": snappedf(seconds, 0.01),
		"steps": sorted.size(),
		"slow_steps": slow,
		"step_mean_ms": snappedf(total / 1000.0 / sorted.size(), 0.001),
		"step_p99_ms": snappedf(sorted[int((sorted.size() - 1) * 0.99)] / 1000.0, 0.001),
		"step_max_ms": snappedf(sorted[sorted.size() - 1] / 1000.0, 0.001),
		"peers": _server.peer_count(),
		"up_bytes_per_second": roundi(stats["sent_bytes"] / seconds),
		"down_bytes_per_second": roundi(stats["received_bytes"] / seconds),
		"sent_packets": stats["sent_packets"],
		"received_packets": stats["received_packets"],
		"late_inputs": _server.late_inputs - _late_reported,
		"missed_inputs": _server.missed_inputs - _missed_reported,
		"invalid_packets": _server.invalid_packets,
		"dropped_packets": _server.dropped_packets,
	})
	_late_reported = _server.late_inputs
	_missed_reported = _server.missed_inputs
	_step_usec.clear()
	_metrics_elapsed = 0.0


func _write(event: String, data: Dictionary) -> void:
	var line: Dictionary = {"time": Time.get_datetime_string_from_system(true), "event": event}
	line.merge(data)
	print(JSON.stringify(line, "", false))


func _parse_arguments(arguments: PackedStringArray) -> PackedStringArray:
	var errors := PackedStringArray()
	var numbers: Dictionary[String, int] = {"--port": _port, "--participants": _participants,
			"--laps": _laps, "--min-players": _min_players, "--seed": _seed,
			"--players": _players}
	for argument: String in arguments:
		if argument == "--once":
			_once = true
			continue
		if argument == "--match":
			_match = true
			continue
		var parts: PackedStringArray = argument.split("=", true, 1)
		var key: String = parts[0]
		var value: String = parts[1] if parts.size() == 2 else ""
		if key == "--bind" and (value == "*" or value.is_valid_ip_address()):
			_bind = value
		elif key == "--track" and TrackRegistry.has(value):
			_track_id = value
		elif key == "--category" and value in CATEGORIES:
			_category = CATEGORIES[value]
		elif numbers.has(key) and value.is_valid_int() and value.length() <= 18:
			numbers[key] = value.to_int()
		else:
			errors.append("Argumento no válido: %s" % argument)
	_port = numbers["--port"]
	_participants = numbers["--participants"]
	_laps = numbers["--laps"]
	_min_players = numbers["--min-players"]
	_seed = numbers["--seed"]
	_players = numbers["--players"]
	if _match and (_players < 1 or _players > _participants):
		errors.append("--match exige --players entre 1 y --participants")
	elif not _match and _players != 0:
		errors.append("--players solo se usa con --match")
	if _port < 1 or _port > 65535:
		errors.append("--port debe estar entre 1 y 65535")
	if _participants < 2 or _participants > RaceConfig.MAX_PARTICIPANTS:
		errors.append("--participants debe estar entre 2 y %d" % RaceConfig.MAX_PARTICIPANTS)
	if _laps < 1 or _laps > NetMessages.MAX_LAPS:
		errors.append("--laps debe estar entre 1 y %d" % NetMessages.MAX_LAPS)
	if _min_players < 1 or _min_players > _participants:
		errors.append("--min-players debe estar entre 1 y --participants")
	return errors


# Lee los datos de la partida y los borra del entorno. Los mensajes nombran la
# variable, nunca su valor.
func _read_secrets() -> PackedStringArray:
	var values: Dictionary[String, String] = {}
	for name: String in ["TOYBOLT_MATCH_ID", "TOYBOLT_TICKET_KEY", "TOYBOLT_TLS_KEY",
			"TOYBOLT_TLS_CERT"]:
		values[name] = OS.get_environment(name)
		OS.unset_environment(name)
	var errors := PackedStringArray()
	_match_id = NetTicket.uuid_bytes(values["TOYBOLT_MATCH_ID"])
	if _match_id.is_empty():
		errors.append("TOYBOLT_MATCH_ID falta o no es un UUID")
	_ticket_key = NetTicket.key_bytes(values["TOYBOLT_TICKET_KEY"])
	if _ticket_key.is_empty():
		errors.append("TOYBOLT_TICKET_KEY falta o no son 64 caracteres hexadecimales")
	_tls = NetEnetTransport.server_tls(values["TOYBOLT_TLS_CERT"], values["TOYBOLT_TLS_KEY"])
	if _tls == null:
		errors.append("TOYBOLT_TLS_KEY o TOYBOLT_TLS_CERT faltan o no son PEM válidos")
	return errors
