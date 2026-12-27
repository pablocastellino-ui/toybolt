extends Node
## Pedidos JSON con tiempo y tamaño máximos. Solo https, o http hacia este equipo.

## El nodo sale del árbol: lo que sigue ya no debe tocar la interfaz.
signal closing

enum Failure { NONE, BLOCKED, NETWORK, TOO_LARGE, INVALID_JSON }

const TIMEOUT: float = 8.0
const MAX_BYTES: int = 262144
const LOCAL_HOSTS: Array[String] = ["127.0.0.1", "[::1]", "localhost"]


class Response:
	extends RefCounted
	var failure: Failure = Failure.NONE
	## Código HTTP; 0 si no hubo respuesta.
	var status: int = 0
	var data: Variant = null
	## Error que no viene de HTTP (por ejemplo, de la tienda).
	var code: String = ""

	func ok() -> bool:
		return code.is_empty() and failure == Failure.NONE and status >= 200 and status < 300

	func error_code() -> String:
		if not code.is_empty():
			return code
		match failure:
			Failure.BLOCKED:
				return "blocked_url"
			Failure.NETWORK:
				return "network"
			Failure.TOO_LARGE:
				return "too_large"
			Failure.INVALID_JSON:
				return "bad_response"
		if ok():
			return ""
		if data is Dictionary and (data as Dictionary).get("error") is Dictionary:
			var error: Dictionary = (data as Dictionary)["error"]
			if error.get("code") is String:
				return error["code"]
		return "http_%d" % status

	## Objeto recibido; vacío si la respuesta no es un objeto.
	func object() -> Dictionary:
		return data if data is Dictionary else {}

	static func failed(error: String) -> Response:
		var made := Response.new()
		made.code = error
		return made


class Pending:
	extends RefCounted
	signal done(result: int, status: int, body: PackedByteArray)
	var node: HTTPRequest


var timeout: float = TIMEOUT
var max_bytes: int = MAX_BYTES
## Al cerrarse no se hacen más pedidos.
var closed: bool = false

var _pending: Array[Pending] = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# Nadie queda esperando una respuesta que ya no puede llegar.
func _exit_tree() -> void:
	closed = true
	closing.emit()
	for pending: Pending in _pending.duplicate():
		pending.node.cancel_request()
		pending.done.emit(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray())


static func is_allowed_url(url: String) -> bool:
	if RegEx.create_from_string("[\\s\\\\@#]").search(url) != null:
		return false
	var found: RegExMatch = RegEx.create_from_string(
			"^(https?)://(\\[[0-9A-Fa-f:.]+\\]|[A-Za-z0-9.-]+)(:[0-9]{1,5})?(/.*)?$").search(url)
	if found == null:
		return false
	return found.get_string(1) == "https" or LOCAL_HOSTS.has(found.get_string(2).to_lower())


## body: null sin cuerpo; si no, se envía como JSON.
func send(method: HTTPClient.Method, url: String, headers: PackedStringArray = PackedStringArray(),
		body: Variant = null) -> Response:
	var response := Response.new()
	if not is_allowed_url(url):
		response.failure = Failure.BLOCKED
		return response
	if closed or not is_inside_tree():
		response.failure = Failure.NETWORK
		return response
	var pending := Pending.new()
	pending.node = HTTPRequest.new()
	pending.node.timeout = timeout
	pending.node.body_size_limit = max_bytes
	# Una redirección podría llevar la sesión a otra dirección.
	pending.node.max_redirects = 0
	pending.node.accept_gzip = false
	add_child(pending.node)
	pending.node.request_completed.connect(func(result: int, status: int,
			_headers: PackedStringArray, content: PackedByteArray) -> void:
		pending.done.emit(result, status, content))
	var all: PackedStringArray = headers.duplicate()
	all.append("Accept: application/json")
	var text: String = ""
	if body != null:
		all.append("Content-Type: application/json")
		text = JSON.stringify(body)
	if pending.node.request(url, all, method, text) != OK:
		pending.node.queue_free()
		response.failure = Failure.NETWORK
		return response
	_pending.append(pending)
	var completed: Array = await pending.done
	_pending.erase(pending)
	pending.node.queue_free()
	var result: int = completed[0]
	response.status = completed[1]
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		response.failure = Failure.TOO_LARGE
		return response
	# Con redirecciones prohibidas, un 3xx se informa como código HTTP.
	if result != HTTPRequest.RESULT_SUCCESS and result != HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
		response.failure = Failure.NETWORK
		return response
	var content: PackedByteArray = completed[2]
	if content.is_empty():
		return response
	var parser := JSON.new()
	if parser.parse(content.get_string_from_utf8()) == OK:
		response.data = parser.data
	elif response.status >= 200 and response.status < 300:
		response.failure = Failure.INVALID_JSON
	return response
