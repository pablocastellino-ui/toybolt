extends RefCounted
## Tienda y backend simulados en memoria para las pruebas.

const PlatformService: GDScript = preload("res://platform/platform_service.gd")


class Platform:
	extends "res://platform/platform_service.gd"
	var outcome: PaymentOutcome = PaymentOutcome.AUTHORIZED
	## Mientras sea true, amigos, invitaciones y pagos no terminan.
	var hold: bool = false
	var invite_queries: int = 0
	var dismissed: Array[String] = []
	var _invites: Array[Invite] = []
	signal sent_invite(connect_data: String)

	func provider_id() -> String:
		return "fake"

	func add_invite(id: String, connect_data: String) -> void:
		var invite := Invite.new()
		invite.id = id
		invite.from_name = "Beto"
		invite.connect_data = connect_data
		_invites.append(invite)

	func start() -> Result:
		return await _wait(null)

	func get_ticket() -> Result:
		return await _wait("ticket")

	func get_friends() -> Result:
		var friend := Friend.new()
		friend.id = "beto"
		friend.display_name = "Beto"
		var list: Array[Friend] = [friend]
		return await _wait(list)

	func send_invite(_friend_id: String, connect_data: String) -> Result:
		sent_invite.emit(connect_data)
		return await _wait(null)

	func get_invites() -> Result:
		invite_queries += 1
		return await _wait(_invites.duplicate())

	func dismiss_invite(invite_id: String) -> Result:
		dismissed.append(invite_id)
		return await _wait(null)

	func authorize_payment(_transaction_id: String) -> PaymentOutcome:
		await _wait(null)
		return outcome

	func _wait(value: Variant) -> Result:
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame
		while hold:
			await tree.process_frame
		return Result.success(value)


class Http:
	extends "res://platform/http_json.gd"
	var requests: PackedStringArray = PackedStringArray()
	var keys: PackedStringArray = PackedStringArray()
	var fail_refresh: bool = false
	var fail_login: bool = false
	## Falla de red en el próximo pedido de orden.
	var fail_order: bool = false
	var fail_confirm: bool = false
	var _generation: int = 0
	var _delivered: bool = false

	## El acceso vigente deja de servir.
	func expire() -> void:
		_generation += 1

	func count(path: String) -> int:
		var total: int = 0
		for request: String in requests:
			if request.ends_with(path):
				total += 1
		return total

	func send(_method: HTTPClient.Method, url: String,
			headers: PackedStringArray = PackedStringArray(), _body: Variant = null) -> Response:
		await (Engine.get_main_loop() as SceneTree).process_frame
		var path: String = url.trim_prefix("http://127.0.0.1:5080")
		requests.append(path)
		if path.begins_with("/v1/auth/"):
			if (path.ends_with("refresh") and fail_refresh) or (path.ends_with("fake") and fail_login):
				return _reply(401, {"error": {"code": "invalid_ticket"}})
			return _reply(200, {"accessToken": "a%d" % _generation, "refreshToken": "r",
					"profile": {"displayName": "Ana"}})
		if not headers.has("Authorization: Bearer a%d" % _generation):
			return _reply(401, null)
		if path == "/v1/store":
			return _reply(200, {"products": [{"id": "p1", "name": "Estrella", "amountMinor": 199,
					"currency": "USD", "owned": _delivered}]})
		if path == "/v1/store/orders" and headers[0].begins_with("Idempotency-Key: "):
			keys.append(headers[0].trim_prefix("Idempotency-Key: "))
			if fail_order:
				fail_order = false
				return _lost()
			return _reply(201, {"id": "o1", "status": "created", "storeTransactionId": "t1"})
		if path == "/v1/store/orders":
			return _reply(200, {"orders": [{"id": "o1", "productName": "Estrella",
					"status": "created", "amountMinor": 199, "currency": "USD"}]})
		if path.ends_with("/confirm"):
			if fail_confirm:
				return _lost()
			var accepted: bool = not _cancelled()
			_delivered = _delivered or accepted
			return _reply(200, {"id": "o1", "status": "delivered" if accepted else "cancelled"})
		return _reply(200, {"items": []})

	func _cancelled() -> bool:
		var platform: Node = get_parent().get("platform") if get_parent() != null else null
		return platform != null and platform.get("outcome") == PlatformService.PaymentOutcome.CANCELLED

	func _reply(status: int, data: Variant) -> Response:
		var response := Response.new()
		response.status = status
		response.data = data
		return response

	func _lost() -> Response:
		var response := Response.new()
		response.failure = Failure.NETWORK
		return response
