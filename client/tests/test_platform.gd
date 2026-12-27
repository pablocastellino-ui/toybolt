extends "res://tests/base_test.gd"
## Tienda y cuenta: direcciones, invitaciones, sesión, compra y sondeo.

const Stubs: GDScript = preload("res://tests/platform_stubs.gd")
const Account: GDScript = preload("res://platform/account.gd")
const HttpJson: GDScript = preload("res://platform/http_json.gd")
const BackendClient: GDScript = preload("res://platform/backend_client.gd")
const InviteLink: GDScript = preload("res://platform/invite_link.gd")
const ExternalText: GDScript = preload("res://platform/external_text.gd")
const StoreScreen: GDScript = preload("res://ui/store_screen.gd")
const FriendsScreen: GDScript = preload("res://ui/friends_screen.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const LobbyScreen: GDScript = preload("res://ui/lobby_screen.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _account(platform: Stubs.Platform, http: Stubs.Http) -> Account:
	var account: Account = Account.new()
	account.setup(platform, http, "http://127.0.0.1:5080")
	_add(account)
	return account


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


func test_only_https_or_local_http() -> void:
	for url: String in ["https://api.example.com/v1", "http://127.0.0.1:5080",
			"http://localhost:5081/sdk", "http://[::1]:5080/v1"]:
		assert_true(HttpJson.is_allowed_url(url), url)
	for url: String in ["http://example.com", "http://192.168.0.2:5080", "ftp://127.0.0.1",
			"http://127.0.0.1.example.com", "http://localhost@example.com",
			"http://localhost.example.com", "http://127.0.0.1 /x", "127.0.0.1:5080", ""]:
		assert_true(not HttpJson.is_allowed_url(url), "se aceptó " + url)


func test_invite_connect_data() -> void:
	assert_equal(InviteLink.parse("race:127.0.0.1:7777"), {"host": "127.0.0.1", "port": 7777})
	assert_equal(InviteLink.parse("race:juego.example.com:65535"),
			{"host": "juego.example.com", "port": 65535})
	assert_equal(InviteLink.parse("race:::1:7777"), {"host": "::1", "port": 7777})
	assert_equal(InviteLink.parse(InviteLink.build("localhost", 1)),
			{"host": "localhost", "port": 1})
	for text: String in ["", "race:", "race:host", "race::7777", "race:host:0",
			"race:host:65536", "race:host:-1", "race:host:+1", "race:host:1e3",
			"race:host:123456", "race:host:7777\n", "race:host\n:7777", "race:a b:7777",
			"race:999.999:7777", "race:-x:7777", "race:http://x:7777", "race:a/b:7777",
			"RACE:host:7777", "join:host:7777", "race:[::1]:7777", "race:x;rm:7777",
			"race:%s:7777" % "a".repeat(300)]:
		assert_true(InviteLink.parse(text).is_empty(), "se aceptó " + text.c_escape())


func test_external_text_and_prices() -> void:
	assert_equal(ExternalText.clean("Ana\n\u202Ex", 10), "Ana  x", "controles")
	assert_equal(ExternalText.clean("abcdef", 3), "abc...", "longitud")
	assert_equal(ExternalText.clean(7), "", "no es texto")
	assert_equal(ExternalText.price(199.0, "USD"), "1,99 USD")
	assert_equal(ExternalText.price(5, "EUR"), "0,05 EUR")
	assert_equal(ExternalText.price(500, "JPY"), "500 JPY")


func test_without_store_argument_nothing_is_created() -> void:
	assert_true(Account.from_arguments(PackedStringArray()) == null, "sin argumentos")
	assert_true(Account.from_arguments(PackedStringArray(
			["--api-url=http://127.0.0.1:5080", "--store-user=beto"])) == null, "sin tienda")


func test_simultaneous_requests_share_one_renewal() -> void:
	var platform := Stubs.Platform.new()
	var http := Stubs.Http.new()
	_add(platform)
	_add(http)
	var client: BackendClient = BackendClient.new(http, platform, "http://127.0.0.1:5080")
	await client.login()
	http.expire()
	var done: Array[HttpJson.Response] = []
	var ask: Callable = func() -> void:
		done.append(await client.get_inventory())
	for index: int in 3:
		ask.call()
	await _frames(20)
	assert_equal(done.size(), 3, "terminaron")
	assert_true(done.all(func(response: HttpJson.Response) -> bool: return response.ok()), "ok")
	assert_equal(http.count("/v1/auth/refresh"), 1, "renovaciones")
	assert_equal(http.count("/v1/auth/fake"), 1, "inicios de sesión")


func test_failed_renewal_logs_in_once() -> void:
	var platform := Stubs.Platform.new()
	var http := Stubs.Http.new()
	_add(platform)
	_add(http)
	var client: BackendClient = BackendClient.new(http, platform, "http://127.0.0.1:5080")
	await client.login()
	http.expire()
	http.fail_refresh = true
	var response: HttpJson.Response = await client.get_inventory()
	assert_true(response.ok(), "se recupera con un ticket nuevo")
	assert_equal(http.count("/v1/auth/fake"), 2, "inicios de sesión")
	http.expire()
	http.fail_login = true
	response = await client.get_inventory()
	assert_true(not response.ok(), "sin sesión falla")
	assert_equal(http.count("/v1/auth/fake"), 3, "un solo intento más")


func test_retry_reuses_the_idempotency_key() -> void:
	var http := Stubs.Http.new()
	var account: Account = _account(Stubs.Platform.new(), http)
	await account.connect_account()
	http.fail_order = true
	await account.buy("p1")
	assert_equal(account.last_error, "network", "primer intento")
	await account.connect_account()
	await account.buy("p1")
	assert_equal(http.keys.size(), 2, "pedidos de orden")
	assert_equal(http.keys[0], http.keys[1], "misma clave")
	assert_true(http.keys[0].length() >= 1 and http.keys[0].length() <= 64, "longitud")
	assert_equal(account.last_error, "", "entregada")


func test_failed_confirm_is_not_shown_as_delivered() -> void:
	var platform := Stubs.Platform.new()
	var http := Stubs.Http.new()
	var account: Account = _account(platform, http)
	await account.connect_account()
	http.fail_confirm = true
	await account.buy("p1")
	assert_equal(account.message, Account.COMPLETES_LATER, "aviso")
	assert_equal(account.last_error, "pending", "código")
	assert_equal(account.products[0]["owned"], false, "no entregado")
	assert_true(not account.buying, "libre")
	# El reintento es el mismo intento.
	http.fail_confirm = false
	await account.buy("p1")
	assert_equal(http.keys[0], http.keys[1], "misma clave")


func test_cancelled_payment_grants_nothing() -> void:
	var platform := Stubs.Platform.new()
	var http := Stubs.Http.new()
	var account: Account = _account(platform, http)
	await account.connect_account()
	platform.outcome = Stubs.Platform.PaymentOutcome.CANCELLED
	await account.buy("p1")
	assert_equal(account.last_error, "cancelled", "código")
	assert_equal(account.products[0]["owned"], false, "no entregado")
	await account.buy("p1")
	assert_true(http.keys[0] != http.keys[1], "tras cancelar, intento nuevo")


func test_only_one_purchase_at_a_time() -> void:
	var platform := Stubs.Platform.new()
	var http := Stubs.Http.new()
	var account: Account = _account(platform, http)
	await account.connect_account()
	platform.hold = true
	account.buy("p1")
	account.buy("p1")
	await _frames(5)
	assert_equal(http.keys.size(), 1, "una sola orden")
	platform.hold = false
	await _frames(10)
	assert_true(not account.buying, "terminó")


func test_invite_polls_do_not_overlap() -> void:
	var platform := Stubs.Platform.new()
	var account: Account = _account(platform, Stubs.Http.new())
	await account.connect_account()
	await _frames(3)
	platform.invite_queries = 0
	platform.hold = true
	for index: int in 4:
		account.poll_invites()
	await _frames(3)
	assert_equal(platform.invite_queries, 1, "consultas en curso")
	platform.hold = false
	await _frames(3)


func test_invalid_invites_are_dismissed() -> void:
	var platform := Stubs.Platform.new()
	platform.add_invite("bad", "race:x:0")
	platform.add_invite("good", "race:127.0.0.1:7777")
	var account: Account = _account(platform, Stubs.Http.new())
	await account.connect_account()
	await _frames(3)
	assert_equal(account.invites.size(), 1, "solo la válida")
	assert_true(platform.dismissed.has("bad"), "la inválida se descarta")
	assert_equal(account.accept_invite("good"), {"host": "127.0.0.1", "port": 7777})
	await account.poll_invites()
	assert_true(account.invites.is_empty(), "no revive")


func test_screens_survive_requests_in_flight() -> void:
	var platform := Stubs.Platform.new()
	platform.add_invite("i1", "race:127.0.0.1:7777")
	var account: Account = _account(platform, Stubs.Http.new())
	var audio: AudioDirector = _add(AudioDirector.new()) as AudioDirector
	var setup: SetupScreen = SetupScreen.new()
	setup.options = RaceOptions.new()
	setup.audio = audio
	setup.account = account
	_add(setup)
	await account.connect_account()
	await _frames(3)
	var store: StoreScreen = StoreScreen.new()
	store.account = account
	store.audio = audio
	_add(store)
	var friends: FriendsScreen = FriendsScreen.new()
	friends.account = account
	friends.audio = audio
	_add(friends)
	await _frames(5)
	assert_equal(account.friends.size(), 1, "amigos")
	var lobby: LobbyScreen = LobbyScreen.new()
	lobby.audio = audio
	lobby.client = NetClient.new()
	lobby.account = account
	_add(lobby)
	lobby.call("_open_friends")
	await _frames(3)
	platform.hold = true
	account.load_friends()
	account.buy("p1")
	for screen: Node in [store, friends]:
		_nodes.erase(screen)
		screen.queue_free()
	platform.hold = false
	await _frames(10)
	assert_true(not account.buying, "la compra termina sin la pantalla")


func test_bad_and_oversized_responses() -> void:
	var http: HttpJson = _add(HttpJson.new()) as HttpJson
	http.max_bytes = 64
	var response: HttpJson.Response = await _serve(http, "200 OK", "{no es json")
	assert_equal(response.failure, HttpJson.Failure.INVALID_JSON, "JSON inválido")
	response = await _serve(http, "200 OK", "{\"a\":\"%s\"}" % "x".repeat(200))
	assert_equal(response.failure, HttpJson.Failure.TOO_LARGE, "demasiado grande")
	response = await _serve(http, "409 Conflict", "{\"error\":{\"code\":\"already_owned\"}}")
	assert_equal(response.error_code(), "already_owned", "código del backend")
	response = await _serve(http, "200 OK", "{\"a\":1}")
	assert_true(response.ok() and response.object()["a"] == 1.0, "respuesta correcta")


# Servidor mínimo de un solo pedido.
func _serve(http: HttpJson, status: String, body: String) -> HttpJson.Response:
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	var answered: Array[bool] = [false]
	var peers: Array[StreamPeerTCP] = []
	var reply: Callable = func() -> void:
		var deadline: int = Time.get_ticks_msec() + 5000
		while not answered[0] and Time.get_ticks_msec() < deadline:
			await _tree().process_frame
			if peers.is_empty() and server.is_connection_available():
				peers.append(server.take_connection())
			if peers.is_empty():
				continue
			peers[0].poll()
			if peers[0].get_available_bytes() > 0:
				peers[0].get_data(peers[0].get_available_bytes())
				var head: String = "HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" \
						% [status, body.to_utf8_buffer().size()]
				peers[0].put_data((head + body).to_utf8_buffer())
				answered[0] = true
	reply.call()
	var response: HttpJson.Response = await http.send(HTTPClient.METHOD_GET,
			"http://127.0.0.1:%d/" % server.get_local_port())
	answered[0] = true
	server.stop()
	await _frames(2)
	return response
