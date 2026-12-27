extends Node
## Estado de la cuenta para la interfaz. Las pantallas llaman sin esperar y
## escuchan las señales: así pueden cerrarse con un pedido en curso.

signal changed
signal store_changed
signal invites_changed
signal friends_changed

enum State { OFF, CONNECTING, ONLINE, OFFLINE }

const HttpJson: GDScript = preload("res://platform/http_json.gd")
const BackendClient: GDScript = preload("res://platform/backend_client.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")
const InviteLink: GDScript = preload("res://platform/invite_link.gd")
const ExternalText: GDScript = preload("res://platform/external_text.gd")
const Social: GDScript = preload("res://platform/social.gd")

## Se carga solo si existe: las versiones publicadas no la incluyen.
const FAKE_PLATFORM: String = "res://platform/fake/fake_platform.gd"
const FAKE_USERS: Array[String] = ["ana", "beto", "carla"]
## Tiendas de prueba y su dirección predeterminada.
const FAKE_STORES: Dictionary[String, String] = {
	"fake": "http://127.0.0.1:5081",
	"fake2": "http://127.0.0.1:5083",
}
const POLL_SECONDS: float = 5.0
## Estados en los que una orden ya no puede entregarse.
const CLOSED_ORDERS: Array[String] = ["cancelled", "failed", "refunded"]
const COMPLETES_LATER: String = "La compra se completará al volver a entrar."

var state: State = State.OFF
## Motivo de que no haya conexión.
var problem: String = ""
var products: Array[Dictionary] = []
var orders: Array[Dictionary] = []
var store_loading: bool = false
var store_error: String = ""
var buying: bool = false
## Resultado de la última compra.
var message: String = ""
var message_is_error: bool = false
## Código de ese resultado; vacío si se entregó.
var last_error: String = ""
var invites: Array[PlatformService.Invite] = []
var friends: Array[PlatformService.Friend] = []
var friends_loading: bool = false
var friends_message: String = ""

var platform: PlatformService = null
var backend: BackendClient = null
## Grupos, amigos y partidas; null si no hay tienda.
var social: Social = null

var _http: HttpJson = null
var _autostart: bool = false
var _platform_started: bool = false
var _polling: bool = false
var _sending_invite: bool = false
var _dismissed: Dictionary = {}
## Clave de idempotencia del intento abierto de cada producto.
var _keys: Dictionary = {}


func _init() -> void:
	# La cuenta sigue funcionando con la carrera en pausa.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sin --store=fake ni --store=fake2 devuelve null: el juego no hace pedidos ni muestra
## botones.
static func from_arguments(arguments: PackedStringArray) -> Node:
	var provider: String = ""
	for id: String in FAKE_STORES:
		if arguments.has("--store=" + id):
			provider = id
	if provider.is_empty():
		return null
	var user: String = "ana"
	var store_url: String = FAKE_STORES[provider]
	var api_url: String = "http://127.0.0.1:5080"
	for argument: String in arguments:
		if argument.begins_with("--store-user="):
			user = argument.trim_prefix("--store-user=")
		elif argument.begins_with("--store-url="):
			store_url = argument.trim_prefix("--store-url=")
		elif argument.begins_with("--api-url="):
			api_url = argument.trim_prefix("--api-url=")
	if not FAKE_USERS.has(user):
		push_warning("Usuario de prueba desconocido; se usa ana.")
		user = "ana"
	var account: Node = (load("res://platform/account.gd") as GDScript).new()
	if not ResourceLoader.exists(FAKE_PLATFORM):
		push_warning("Esta versión del juego no incluye la tienda de prueba.")
		account.set("problem", "Esta versión no incluye la tienda de prueba.")
		return account
	var http: HttpJson = HttpJson.new()
	var service: PlatformService = (load(FAKE_PLATFORM) as GDScript).new()
	service.call("setup", http, store_url, user, provider)
	account.call("setup", service, http, api_url)
	account.set("_autostart", true)
	(account.get("social") as Social).auto_connect = true
	return account


func setup(service: PlatformService, http: HttpJson, api_url: String) -> void:
	platform = service
	_http = http
	backend = BackendClient.new(http, service, api_url)
	state = State.OFFLINE
	# Al salir del juego, los pedidos pendientes terminan sin avisar a las pantallas.
	http.closing.connect(set_block_signals.bind(true))
	add_child(http)
	add_child(service)
	social = Social.new()
	social.setup(self, api_url, http)
	add_child(social)


func _ready() -> void:
	var timer := Timer.new()
	timer.wait_time = POLL_SECONDS
	timer.autostart = true
	timer.timeout.connect(poll_invites)
	add_child(timer)
	if _autostart:
		connect_account.call_deferred()


func display_name() -> String:
	if backend != null and backend.profile.get("displayName") is String:
		return ExternalText.clean(backend.profile["displayName"], 24)
	return ExternalText.clean(platform.display_name(), 24) if platform != null else ""


func is_online() -> bool:
	return state == State.ONLINE


func overlay_active() -> bool:
	return platform != null and platform.is_overlay_active()


func pending_notices() -> Array[Dictionary]:
	return orders.filter(func(order: Dictionary) -> bool:
		return order.get("noticePending") == true)


## Entra en la tienda y en el backend. También sirve para reintentar.
func connect_account() -> void:
	if platform == null or state == State.CONNECTING:
		return
	_set_state(State.CONNECTING)
	if not _platform_started:
		var started: PlatformService.Result = await platform.start()
		if not started.ok():
			_set_state(State.OFFLINE, "La tienda de prueba no responde.")
			return
		_platform_started = true
		poll_invites()
	var session: HttpJson.Response = await backend.login()
	if not session.ok():
		_set_state(State.OFFLINE, _describe(session.error_code()))
		return
	_set_state(State.ONLINE)
	await load_store()


## Reintenta lo que haya fallado.
func retry() -> void:
	if state == State.ONLINE:
		await load_store()
	else:
		await connect_account()


## Catálogo, historial y avisos.
func load_store() -> void:
	if state != State.ONLINE or store_loading:
		return
	store_loading = true
	store_error = ""
	store_changed.emit()
	var catalog: HttpJson.Response = await backend.get_store()
	var history: HttpJson.Response = catalog
	if catalog.ok():
		history = await backend.get_orders()
	store_loading = false
	if not history.ok():
		store_error = _describe(history.error_code())
		if history.failure == HttpJson.Failure.NETWORK:
			_set_state(State.OFFLINE, store_error)
	else:
		products = _objects(catalog.object().get("products"))
		orders = _objects(history.object().get("orders"))
	store_changed.emit()


func buy(product_id: String) -> void:
	if buying or state != State.ONLINE:
		return
	buying = true
	_say("Procesando la compra...", false, "")
	await _purchase(product_id)
	buying = false
	store_changed.emit()
	# El catálogo dice qué se entregó: nunca se marca nada por cuenta propia.
	await load_store()


func acknowledge(order_id: String) -> void:
	var response: HttpJson.Response = await backend.acknowledge_order(order_id)
	if response.ok():
		await load_store()
	else:
		_say(_describe(response.error_code()), true, response.error_code())


func load_friends() -> void:
	if friends_loading or not _platform_started:
		return
	friends_loading = true
	friends_message = ""
	friends_changed.emit()
	var result: PlatformService.Result = await platform.get_friends()
	friends_loading = false
	if result.ok():
		friends.assign(result.value)
	else:
		friends_message = "No se pudo cargar la lista de amigos."
	friends_changed.emit()


## Envía una invitación de la tienda con ese dato de conexión.
func send_invite(friend_id: String, connect_data: String) -> bool:
	if _sending_invite or not _platform_started:
		return false
	_sending_invite = true
	var result: PlatformService.Result = await platform.send_invite(friend_id, connect_data)
	_sending_invite = false
	return result.ok()


## Nunca hay dos consultas a la vez.
func poll_invites() -> void:
	if _polling or not _platform_started:
		return
	_polling = true
	var result: PlatformService.Result = await platform.get_invites()
	_polling = false
	if not result.ok():
		return
	var next: Array[PlatformService.Invite] = []
	for invite: PlatformService.Invite in result.value:
		if _dismissed.has(invite.id):
			continue
		if InviteLink.parse(invite.connect_data).is_empty():
			_dismiss(invite.id)
			continue
		next.append(invite)
	if _ids(next) != _ids(invites):
		invites = next
		invites_changed.emit()


## El token de grupo de la invitación aceptada, o vacío si ya no está.
func accept_invite(invite_id: String) -> String:
	for invite: PlatformService.Invite in invites:
		if invite.id == invite_id:
			var token: String = InviteLink.parse(invite.connect_data)
			reject_invite(invite_id)
			return token
	return ""


func reject_invite(invite_id: String) -> void:
	invites = invites.filter(func(invite: PlatformService.Invite) -> bool:
		return invite.id != invite_id)
	_dismiss(invite_id)
	invites_changed.emit()


func _dismiss(invite_id: String) -> void:
	# Una consulta en vuelo no debe revivirla.
	_dismissed[invite_id] = true
	platform.dismiss_invite(invite_id)


func _purchase(product_id: String) -> void:
	var reused: bool = _keys.has(product_id)
	var response: HttpJson.Response = await _create_order(product_id)
	if response.ok() and reused and CLOSED_ORDERS.has(response.object().get("status")):
		# El intento anterior ya terminó: este es uno nuevo.
		_keys.erase(product_id)
		response = await _create_order(product_id)
	if not response.ok():
		var code: String = response.error_code()
		if ["already_owned", "product_not_found", "idempotency_conflict",
				"invalid_request"].has(code):
			_keys.erase(product_id)
		_say(_describe(code), true, code)
		return
	var order: Dictionary = response.object()
	var order_id: String = str(order.get("id", ""))
	var status: String = str(order.get("status", ""))
	if status == "created":
		var outcome: PlatformService.PaymentOutcome = await platform.authorize_payment(
				str(order.get("storeTransactionId", "")))
		if outcome == PlatformService.PaymentOutcome.CANCELLED:
			_keys.erase(product_id)
			# Que el backend cierre la orden.
			await backend.confirm_order(order_id)
			_say("Compra cancelada. No se cobró nada.", false, "cancelled")
			return
		if outcome != PlatformService.PaymentOutcome.AUTHORIZED:
			_say("No se pudo completar el pago. Si llegaste a autorizarlo, "
					+ "la compra se completará al volver a entrar.", true, "payment_error")
			return
	if status != "delivered" and not CLOSED_ORDERS.has(status):
		var confirmed: HttpJson.Response = await backend.confirm_order(order_id)
		status = str(confirmed.object().get("status", "")) if confirmed.ok() else ""
	if status == "delivered":
		_keys.erase(product_id)
		_say("Compra entregada.", false, "")
	elif CLOSED_ORDERS.has(status):
		_keys.erase(product_id)
		_say("La compra no se completó.", true, status)
	else:
		_say(COMPLETES_LATER, true, "pending")


func _create_order(product_id: String) -> HttpJson.Response:
	if not _keys.has(product_id):
		_keys[product_id] = Crypto.new().generate_random_bytes(16).hex_encode()
	return await backend.create_order(product_id, _keys[product_id])


func _say(text: String, error: bool, code: String) -> void:
	message = text
	message_is_error = error
	last_error = code
	store_changed.emit()


func _set_state(value: State, reason: String = "") -> void:
	state = value
	problem = reason
	changed.emit()


static func _describe(code: String) -> String:
	match code:
		"network":
			return "El servidor no responde."
		"store_unavailable":
			return "La tienda no está disponible."
		"already_owned":
			return "Ya tienes ese artículo."
		"product_not_found":
			return "Ese producto ya no existe."
		"blocked_url":
			return "La dirección del servidor no está permitida: usa https."
		"invalid_ticket":
			return "No se pudo iniciar sesión con la tienda."
	return "No se pudo completar el pedido (%s)." % ExternalText.clean(code, 40)


static func _objects(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for item: Variant in value:
			if item is Dictionary:
				result.append(item)
	return result


static func _ids(list: Array[PlatformService.Invite]) -> Array:
	return list.map(func(invite: PlatformService.Invite) -> String: return invite.id)
