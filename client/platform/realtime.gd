extends Node
## Avisos del backend por WebSocket (GET /v1/ws, backend/SOCIAL.md). Solo recibe. Reintenta
## con espera creciente; si otra sesión toma el lugar (código 4000) no insiste.

signal message_received(data: Dictionary)
signal status_changed

const HttpJson: GDScript = preload("res://platform/http_json.gd")

const MAX_BYTES: int = 262144
const REPLACED_CODE: int = 4000
const CONNECT_TIMEOUT: float = 10.0
const MIN_DELAY: float = 1.0
const MAX_DELAY: float = 30.0

enum Status { OFF, WAITING, CHECKING, CONNECTING, OPEN, REPLACED }


class Link:
	extends RefCounted
	var _peer: WebSocketPeer = WebSocketPeer.new()

	func open(url: String, headers: PackedStringArray) -> Error:
		_peer.handshake_headers = headers
		_peer.inbound_buffer_size = MAX_BYTES
		_peer.heartbeat_interval = 15.0
		return _peer.connect_to_url(url)

	func poll() -> void:
		_peer.poll()

	func state() -> WebSocketPeer.State:
		return _peer.get_ready_state()

	## Mensajes de texto pendientes.
	func take() -> PackedStringArray:
		var result := PackedStringArray()
		while _peer.get_available_packet_count() > 0:
			var packet: PackedByteArray = _peer.get_packet()
			if _peer.was_string_packet() and packet.size() <= MAX_BYTES:
				result.append(packet.get_string_from_utf8())
		return result

	func close_code() -> int:
		return _peer.get_close_code()

	func close() -> void:
		_peer.close(1000)


## Las pruebas la reemplazan.
var link_factory: Callable = func() -> Link: return Link.new()
## Asíncrona: () -> bool. Renueva la sesión si el acceso venció.
var session_check: Callable
## () -> PackedStringArray con la sesión y la versión; el token nunca va en la dirección.
var headers: Callable
## Dirección http(s) de la API.
var api_url: String = ""
var status: Status = Status.OFF
var wait: float = 0.0
var attempt: int = 0

var _link: Link = null
var _elapsed: float = 0.0
var _generation: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_random.randomize()


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	advance(delta)


## wss, salvo http hacia este equipo; vacío si la dirección no está permitida.
static func socket_url(url: String) -> String:
	if not HttpJson.is_allowed_url(url):
		return ""
	return "ws" + url.trim_suffix("/").trim_prefix("http") + "/v1/ws"


## Espera antes del intento número `tries` (desde 0); `unit` entre 0 y 1 la hace variar.
static func delay_for(tries: int, unit: float) -> float:
	return clampf(pow(2.0, mini(tries, 5)) * (0.8 + 0.4 * unit), MIN_DELAY, MAX_DELAY)


func start() -> void:
	if status == Status.OFF or status == Status.REPLACED:
		attempt = 0
		_connect()


func stop() -> void:
	_generation += 1
	_drop()
	status = Status.OFF


func advance(delta: float) -> void:
	if status == Status.WAITING:
		wait -= delta
		if wait <= 0.0:
			_connect()
		return
	if status != Status.CONNECTING and status != Status.OPEN:
		return
	_link.poll()
	var state: WebSocketPeer.State = _link.state()
	if state == WebSocketPeer.STATE_OPEN and status == Status.CONNECTING:
		_set_status(Status.OPEN)
	for text: String in _link.take():
		_receive(text)
		# Atender un mensaje pudo detener la conexión.
		if _link == null:
			return
	if state == WebSocketPeer.STATE_CLOSED:
		if _link.close_code() == REPLACED_CODE:
			_link = null
			_set_status(Status.REPLACED)
		else:
			_retry_later()
	elif status == Status.CONNECTING:
		_elapsed += delta
		if _elapsed > CONNECT_TIMEOUT:
			_retry_later()


func _connect() -> void:
	_generation += 1
	var generation: int = _generation
	_set_status(Status.CHECKING)
	var ready: bool = true
	if session_check.is_valid():
		ready = await session_check.call()
	if generation != _generation:
		return
	var url: String = socket_url(api_url)
	if not ready or url.is_empty():
		_retry_later()
		return
	_link = link_factory.call() as Link
	_elapsed = 0.0
	if _link.open(url, headers.call()) != OK:
		_retry_later()
		return
	_set_status(Status.CONNECTING)


func _receive(text: String) -> void:
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary \
			or not (parser.data as Dictionary).get("type") is String:
		return
	attempt = 0
	message_received.emit(parser.data)


func _retry_later() -> void:
	_drop()
	wait = delay_for(attempt, _random.randf())
	attempt += 1
	_set_status(Status.WAITING)


func _drop() -> void:
	if _link != null:
		_link.close()
		_link = null


func _set_status(value: Status) -> void:
	status = value
	status_changed.emit()
