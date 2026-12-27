extends RefCounted
## Rutas /v1 del contrato (backend/README.md). Los tokens viven solo en memoria.

signal _renewed(response: HttpJson.Response)

const HttpJson: GDScript = preload("res://platform/http_json.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")

## Perfil de la última sesión: playerId, displayName y provider.
var profile: Dictionary = {}

var _http: HttpJson
var _platform: PlatformService
var _url: String
var _access: String = ""
var _refresh: String = ""
var _renewing: bool = false


func _init(http: HttpJson, platform: PlatformService, url: String) -> void:
	_http = http
	_platform = platform
	_url = url.trim_suffix("/")


## Inicia sesión con una credencial nueva de la tienda.
func login() -> HttpJson.Response:
	var ticket: PlatformService.Result = await _platform.get_ticket()
	if not ticket.ok():
		return HttpJson.Response.failed(ticket.error)
	var response: HttpJson.Response = await _http.send(HTTPClient.METHOD_POST,
			"%s/v1/auth/%s" % [_url, _platform.provider_id()], PackedStringArray(),
			{"ticket": ticket.value})
	return _keep_session(response)


## Acceso vigente, para la cabecera del WebSocket.
func access_token() -> String:
	return _access


## Cualquier ruta /v1 con la sesión y su renovación compartida.
func request(method: HTTPClient.Method, path: String, body: Variant = null,
		headers: PackedStringArray = PackedStringArray()) -> HttpJson.Response:
	return await _call(method, path, body, headers)


func get_profile() -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_GET, "/profile")


func get_inventory() -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_GET, "/inventory")


func get_store() -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_GET, "/store")


func create_order(product_id: String, idempotency_key: String) -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_POST, "/store/orders", {"productId": product_id},
			PackedStringArray(["Idempotency-Key: " + idempotency_key]))


func confirm_order(order_id: String) -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_POST,
			"/store/orders/%s/confirm" % order_id.uri_encode())


func get_orders() -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_GET, "/store/orders")


func acknowledge_order(order_id: String) -> HttpJson.Response:
	return await _call(HTTPClient.METHOD_POST,
			"/store/orders/%s/acknowledge" % order_id.uri_encode())


func _call(method: HTTPClient.Method, path: String, body: Variant = null,
		headers: PackedStringArray = PackedStringArray()) -> HttpJson.Response:
	var used: String = _access
	var response: HttpJson.Response = await _authorized(method, path, body, headers)
	if response.status != 401:
		return response
	# Si el acceso ya cambió, otro pedido lo renovó mientras este viajaba.
	if used == _access:
		var renewal: HttpJson.Response = await _renew()
		if not renewal.ok():
			return renewal
	return await _authorized(method, path, body, headers)


func _authorized(method: HTTPClient.Method, path: String, body: Variant,
		headers: PackedStringArray) -> HttpJson.Response:
	var all: PackedStringArray = headers.duplicate()
	all.append("Authorization: Bearer " + _access)
	return await _http.send(method, _url + "/v1" + path, all, body)


# Los pedidos simultáneos comparten una sola renovación: reusar un token cambiado
# revoca la sesión entera.
func _renew() -> HttpJson.Response:
	if _renewing:
		return await _renewed
	_renewing = true
	var response: HttpJson.Response = null
	if not _refresh.is_empty():
		response = _keep_session(await _http.send(HTTPClient.METHOD_POST,
				_url + "/v1/auth/refresh", PackedStringArray(), {"refreshToken": _refresh}))
	if response == null or not response.ok():
		response = await login()
	_renewing = false
	_renewed.emit(response)
	return response


func _keep_session(response: HttpJson.Response) -> HttpJson.Response:
	if not response.ok():
		return response
	var session: Dictionary = response.object()
	if not session.get("accessToken") is String or not session.get("refreshToken") is String \
			or not session.get("profile") is Dictionary:
		return HttpJson.Response.failed("bad_response")
	_access = session["accessToken"]
	_refresh = session["refreshToken"]
	profile = session["profile"]
	return response
