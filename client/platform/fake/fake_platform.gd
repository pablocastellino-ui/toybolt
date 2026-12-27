extends "res://platform/platform_service.gd"
## Tienda de prueba: usa /sdk de Toybolt.FakeStore. No cobra dinero.

const HttpJson: GDScript = preload("res://platform/http_json.gd")
const ExternalText: GDScript = preload("res://platform/external_text.gd")
const PaymentOverlay: GDScript = preload("res://platform/fake/payment_overlay.gd")

## Decide un pago sin interfaz: (transacción: Dictionary) -> bool. Vacío: superposición.
var prompt: Callable = Callable()

var _http: HttpJson
var _url: String
var _user: String
var _token: String = ""
var _name: String = ""
var _overlay: PaymentOverlay = null
var _seen: Dictionary = {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## "fake" o "fake2": la segunda tienda de prueba.
var _provider: String = "fake"


func setup(http: HttpJson, url: String, user: String, provider: String = "fake") -> void:
	_provider = provider
	_http = http
	_url = url.trim_suffix("/")
	_user = user


func provider_id() -> String:
	return _provider


func display_name() -> String:
	return _name


func is_overlay_active() -> bool:
	return _overlay != null


func start() -> Result:
	var response: HttpJson.Response = await _http.send(HTTPClient.METHOD_POST,
			_url + "/sdk/login", PackedStringArray(), {"user": _user})
	if not response.ok() or not response.object().get("sdkToken") is String:
		return Result.failure(response.error_code() if not response.ok() else "bad_response")
	_token = response.object()["sdkToken"]
	_name = str(response.object().get("displayName", _user))
	return Result.success()


func get_ticket() -> Result:
	var response: HttpJson.Response = await _sdk(HTTPClient.METHOD_POST, "/ticket")
	if not response.ok():
		return Result.failure(response.error_code())
	if not response.object().get("ticket") is String:
		return Result.failure("bad_response")
	return Result.success(response.object()["ticket"])


func get_friends() -> Result:
	var response: HttpJson.Response = await _sdk(HTTPClient.METHOD_GET, "/friends")
	if not response.ok():
		return Result.failure(response.error_code())
	var friends: Array[Friend] = []
	for item: Dictionary in _list(response, "friends"):
		var friend := Friend.new()
		friend.id = str(item.get("userId", ""))
		friend.display_name = str(item.get("displayName", ""))
		friend.online = item.get("online") == true
		friends.append(friend)
	return Result.success(friends)


func send_invite(friend_id: String, connect_data: String) -> Result:
	var response: HttpJson.Response = await _sdk(HTTPClient.METHOD_POST, "/invites",
			{"toUserId": friend_id, "connect": connect_data})
	return Result.success() if response.ok() else Result.failure(response.error_code())


func get_invites() -> Result:
	var response: HttpJson.Response = await _sdk(HTTPClient.METHOD_GET, "/invites")
	if not response.ok():
		return Result.failure(response.error_code())
	var invites: Array[Invite] = []
	for item: Dictionary in _list(response, "invites"):
		var invite := Invite.new()
		invite.id = str(item.get("id", ""))
		invite.from_id = str(item.get("fromUserId", ""))
		invite.from_name = str(item.get("fromDisplayName", ""))
		invite.connect_data = str(item.get("connect", ""))
		invites.append(invite)
		if not _seen.has(invite.id):
			_seen[invite.id] = true
			invite_received.emit(invite)
	return Result.success(invites)


func dismiss_invite(invite_id: String) -> Result:
	var response: HttpJson.Response = await _sdk(HTTPClient.METHOD_DELETE,
			"/invites/" + invite_id.uri_encode())
	return Result.success() if response.ok() else Result.failure(response.error_code())


func authorize_payment(transaction_id: String) -> PaymentOutcome:
	if _overlay != null or transaction_id.is_empty():
		return PaymentOutcome.ERROR
	var path: String = "/transactions/" + transaction_id.uri_encode()
	var found: HttpJson.Response = await _sdk(HTTPClient.METHOD_GET, path)
	if not found.ok():
		return PaymentOutcome.ERROR
	# Un intento anterior pudo dejarlo resuelto.
	match found.object().get("status"):
		"authorized", "completed":
			return PaymentOutcome.AUTHORIZED
		"cancelled", "refunded":
			return PaymentOutcome.CANCELLED
		"pending":
			pass
		_:
			return PaymentOutcome.ERROR
	var accepted: bool = await _ask(found.object())
	var done: HttpJson.Response = await _sdk(HTTPClient.METHOD_POST,
			path + ("/authorize" if accepted else "/cancel"))
	if done.ok():
		return PaymentOutcome.AUTHORIZED if accepted else PaymentOutcome.CANCELLED
	# La respuesta pudo perderse: se consulta qué quedó.
	var after: HttpJson.Response = await _sdk(HTTPClient.METHOD_GET, path)
	if ["authorized", "completed"].has(after.object().get("status")):
		return PaymentOutcome.AUTHORIZED
	if not accepted:
		return PaymentOutcome.CANCELLED
	return PaymentOutcome.ERROR


func _ask(transaction: Dictionary) -> bool:
	if prompt.is_valid():
		return prompt.call(transaction)
	_overlay = PaymentOverlay.new()
	_overlay.product = ExternalText.clean(transaction.get("productName"), 60)
	_overlay.price = ExternalText.price(transaction.get("amountMinor"),
			transaction.get("currency"))
	add_child(_overlay)
	overlay_changed.emit(true)
	var accepted: bool = await _overlay.decided
	_overlay.close()
	_overlay = null
	overlay_changed.emit(false)
	return accepted


# La tienda de prueba guarda todo en memoria: si se reinicia, hay que volver a entrar.
func _sdk(method: HTTPClient.Method, path: String, body: Variant = null) -> HttpJson.Response:
	var response: HttpJson.Response = await _authorized(method, path, body)
	if response.status == 401:
		var again: Result = await start()
		if again.ok():
			response = await _authorized(method, path, body)
	return response


func _authorized(method: HTTPClient.Method, path: String, body: Variant) -> HttpJson.Response:
	return await _http.send(method, _url + "/sdk" + path,
			PackedStringArray(["Authorization: Bearer " + _token]), body)


static func _list(response: HttpJson.Response, key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var value: Variant = response.object().get(key)
	if value is Array:
		for item: Variant in value:
			if item is Dictionary:
				result.append(item)
	return result
