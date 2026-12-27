extends SceneTree
## Prueba de la tienda contra un backend real, sin interfaz. Una línea JSON por paso.
## Uso: --headless --script res://tools/store_probe.gd --
##   --scenario=flow|interrupt|recover|refunded [--api-url=URL] [--store-url=URL] [--wait=SEGUNDOS]
## El reembolso de "refunded" lo dispara quien ejecuta la prueba.

const Account: GDScript = preload("res://platform/account.gd")
const HttpJson: GDScript = preload("res://platform/http_json.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")

const PRODUCT: String = "test_sticker_star"
const INVITE_PORT: int = 7777

var _arguments: PackedStringArray
var _failed: bool = false
## Respuesta al próximo pedido de pago.
var _accept_payment: bool = true
## Espera máxima a que el backend procese un reembolso.
var _wait_seconds: int = 75


func _initialize() -> void:
	await process_frame
	_arguments = OS.get_cmdline_user_args()
	var scenario: String = ""
	for argument: String in _arguments:
		if argument.begins_with("--scenario="):
			scenario = argument.trim_prefix("--scenario=")
		elif argument.begins_with("--wait="):
			_wait_seconds = argument.trim_prefix("--wait=").to_int()
	match scenario:
		"flow":
			await _flow()
		"interrupt":
			await _interrupt()
		"recover":
			await _recover()
		"refunded":
			await _refunded()
		_:
			_step("scenario", false, {"error": "escenario desconocido"})
	for child: Node in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failed else 0)


func _flow() -> void:
	var ana: Account = await _enter("ana")
	var beto: Account = await _enter("beto")
	if ana == null or beto == null:
		return
	var friends: PlatformService.Result = await ana.platform.get_friends()
	var target: String = ""
	if friends.ok():
		for friend: PlatformService.Friend in friends.value:
			if friend.display_name.to_lower() == "beto" or friend.id == "beto":
				target = friend.id
	if not _step("friends", not target.is_empty()):
		return
	var sent: PlatformService.Result = await ana.platform.send_invite(target,
			Account.InviteLink.build("127.0.0.1", INVITE_PORT))
	_step("invite_sent", sent.ok(), {"error": sent.error})
	var invite: String = await _invite_on(beto)
	if _step("invite_received", not invite.is_empty()):
		var joined: Dictionary = beto.accept_invite(invite)
		_step("invite_data", joined.get("port") == INVITE_PORT)
		# El descarte viaja sin esperarse: se consulta hasta que la tienda lo aplique.
		var gone: bool = false
		for attempt: int in 20:
			var left: PlatformService.Result = await beto.platform.get_invites()
			gone = left.ok() and (left.value as Array).all(
					func(item: PlatformService.Invite) -> bool: return item.id != invite)
			if gone:
				break
			await create_timer(0.25).timeout
		_step("invite_dismissed", gone)
	await ana.buy(PRODUCT)
	_step("purchase", ana.last_error.is_empty(), {"error": ana.last_error})
	var count: int = await _owned(ana)
	_step("inventory_once", count == 1, {"count": count})
	await ana.buy(PRODUCT)
	_step("already_owned", ana.last_error == "already_owned", {"error": ana.last_error})
	var carla: Account = await _enter("carla")
	if carla == null:
		return
	_accept_payment = false
	await carla.buy(PRODUCT)
	_accept_payment = true
	_step("cancelled", carla.last_error == "cancelled", {"error": carla.last_error})
	count = await _owned(carla)
	_step("nothing_granted", count == 0, {"count": count})


# Autoriza el pago y termina sin confirmar, como un corte a mitad de la compra.
func _interrupt() -> void:
	var beto: Account = await _enter("beto")
	if beto == null:
		return
	var order: HttpJson.Response = await beto.backend.create_order(PRODUCT,
			Crypto.new().generate_random_bytes(16).hex_encode())
	if not _step("order", order.ok(), {"error": order.error_code()}):
		return
	var outcome: PlatformService.PaymentOutcome = await beto.platform.authorize_payment(
			str(order.object().get("storeTransactionId", "")))
	_step("authorized", outcome == PlatformService.PaymentOutcome.AUTHORIZED)


func _recover() -> void:
	var beto: Account = await _enter("beto")
	if beto == null:
		return
	var count: int = await _owned(beto)
	_step("delivered_once", count == 1, {"count": count})


func _refunded() -> void:
	var ana: Account = await _enter("ana")
	if ana == null:
		return
	var count: int = -1
	var deadline: int = Time.get_ticks_msec() + _wait_seconds * 1000
	while true:
		count = await _owned(ana)
		await ana.load_store()
		if (count == 0 and not ana.pending_notices().is_empty()) \
				or Time.get_ticks_msec() >= deadline:
			break
		await create_timer(2.0).timeout
	_step("item_removed", count == 0, {"count": count})
	var notices: Array[Dictionary] = ana.pending_notices()
	if not _step("notice", not notices.is_empty()):
		return
	for order: Dictionary in notices:
		await ana.acknowledge(str(order.get("id", "")))
	_step("notice_seen", ana.pending_notices().is_empty() and ana.store_error.is_empty())


func _enter(user: String) -> Account:
	var arguments: PackedStringArray = PackedStringArray(["--store=fake", "--store-user=" + user])
	for argument: String in _arguments:
		if argument.begins_with("--api-url=") or argument.begins_with("--store-url="):
			arguments.append(argument)
	var account: Account = Account.from_arguments(arguments)
	account.set("_autostart", false)
	account.platform.set("prompt", func(_transaction: Dictionary) -> bool:
		return _accept_payment)
	root.add_child(account)
	await account.connect_account()
	if not _step("login_" + user, account.state == Account.State.ONLINE,
			{"error": account.problem}):
		return null
	return account


func _invite_on(account: Account) -> String:
	for attempt: int in 20:
		await account.poll_invites()
		if not account.invites.is_empty():
			return account.invites[0].id
		await create_timer(0.25).timeout
	return ""


## Cuántas veces está el producto en el inventario; -1 si no se pudo consultar.
func _owned(account: Account) -> int:
	var inventory: HttpJson.Response = await account.backend.get_inventory()
	if not inventory.ok() or not inventory.object().get("items") is Array:
		return -1
	var count: int = 0
	for item: Variant in inventory.object()["items"]:
		if item is Dictionary and item.get("productId") == PRODUCT:
			count += 1
	return count


func _step(name: String, ok: bool, extra: Dictionary = {}) -> bool:
	var line: Dictionary = {"step": name, "ok": ok}
	for key: String in extra:
		if not (extra[key] is String and (extra[key] as String).is_empty()):
			line[key] = extra[key]
	print(JSON.stringify(line))
	_failed = _failed or not ok
	return ok
