extends "res://tests/base_test.gd"
## Grupos en el cliente: revisiones, WebSocket, invitaciones, errores, chat y partida.

const Stubs: GDScript = preload("res://tests/platform_stubs.gd")
const Fake: GDScript = preload("res://tests/social_stubs.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const SocialData: GDScript = preload("res://platform/social_data.gd")
const Realtime: GDScript = preload("res://platform/realtime.gd")
const HttpJson: GDScript = preload("res://platform/http_json.gd")

const SETTINGS: String = "user://test_social.json"

var _nodes: Array[Node] = []
var _platform: Stubs.Platform
var _http: Fake.Http
var _account: Account
var _social: Social
var _links: Array[Fake.Link] = []


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	_platform = Stubs.Platform.new()
	_http = Fake.Http.new()
	_account = Account.new()
	_account.setup(_platform, _http, "http://127.0.0.1:5080")
	_social = _account.social
	_social.settings_path = SETTINGS
	_social.realtime.link_factory = func() -> Realtime.Link:
		_links.append(Fake.Link.new())
		return _links.back()
	(Engine.get_main_loop() as SceneTree).root.add_child(_account)
	_nodes.append(_account)


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	_links.clear()
	DirAccess.remove_absolute(SETTINGS)


func _frames(count: int) -> void:
	for index: int in count:
		await (Engine.get_main_loop() as SceneTree).process_frame


func _online() -> void:
	await _account.connect_account()
	await _frames(3)


# Abre el WebSocket simulado.
func _open_socket() -> Fake.Link:
	_social.realtime.start()
	await _frames(3)
	var link: Fake.Link = _links.back()
	link.current = WebSocketPeer.STATE_OPEN
	_social.realtime.advance(0.1)
	return link


func _send(link: Fake.Link, data: Dictionary) -> void:
	link.inbox.append(JSON.stringify(data))
	_social.realtime.advance(0.1)


func test_older_revisions_are_discarded() -> void:
	await _online()
	_social.handle_message({"type": "group", "group": Fake.group(5)})
	var older: Dictionary = Fake.group(4)
	older["laps"] = 7
	_social.handle_message({"type": "group", "group": older})
	assert_equal([_social.group["revision"], _social.group["laps"]], [5, 1], "vieja")
	_social.handle_message({"type": "group", "group": Fake.group(6)})
	assert_equal(_social.group["revision"], 6, "nueva")
	_social.handle_message({"type": "group", "group": null, "reason": "kicked"})
	assert_true(not _social.in_group() and _social.message_is_error, "expulsado")
	# Una respuesta atrasada no lo devuelve; volver a entrar sí.
	_social.handle_message({"type": "group", "group": Fake.group(6)})
	assert_true(not _social.in_group(), "atrasada tras salir")
	_social.handle_message({"type": "group", "group": Fake.group(8)})
	assert_true(_social.in_group(), "vuelve a entrar")


func test_socket_headers_state_after_reconnect_and_backoff() -> void:
	await _online()
	var link: Fake.Link = await _open_socket()
	assert_equal(link.url, "ws://127.0.0.1:5080/v1/ws", "sin token en la dirección")
	assert_true(link.headers.has("Authorization: Bearer acceso"), "sesión")
	assert_true(link.headers.has("X-Toybolt-Protocol: %d" % NetProtocol.VERSION), "protocolo")
	_send(link, {"type": "state", "group": Fake.group(3), "invites": [], "match": null})
	assert_equal(_social.group["revision"], 3, "estado completo")
	var checks: int = _http.count("GET /profile")
	link.current = WebSocketPeer.STATE_CLOSED
	_social.realtime.advance(0.1)
	assert_equal(_social.realtime.status, Realtime.Status.WAITING, "espera")
	assert_true(_social.realtime.wait >= 1.0 and _social.realtime.wait <= 1.2, "primera espera")
	_social.realtime.advance(2.0)
	await _frames(3)
	assert_equal(_links.size(), 2, "reconecta")
	assert_equal(_http.count("GET /profile"), checks + 1, "comprueba la sesión antes")
	link = _links.back()
	link.current = WebSocketPeer.STATE_CLOSED
	_social.realtime.advance(0.1)
	assert_true(_social.realtime.wait > 1.5, "espera creciente")
	_social.realtime.advance(40.0)
	await _frames(3)
	link = _links.back()
	link.current = WebSocketPeer.STATE_OPEN
	_send(link, {"type": "state", "group": null, "invites": [], "match": null})
	assert_true(not _social.in_group(), "sin grupo tras reconectar")
	assert_equal(_social.realtime.attempt, 0, "la espera vuelve a empezar")


func test_backoff_limits() -> void:
	for attempt: int in 20:
		for unit: float in [0.0, 0.5, 1.0]:
			var delay: float = Realtime.delay_for(attempt, unit)
			assert_true(delay >= 1.0 and delay <= 30.0, "%d: %f" % [attempt, delay])
	assert_true(Realtime.delay_for(10, 0.0) != Realtime.delay_for(10, 0.5), "varía")
	assert_equal(Realtime.socket_url("https://api.example.com/"),
			"wss://api.example.com/v1/ws")
	assert_equal(Realtime.socket_url("http://example.com"), "", "sin cifrar y remoto")


func test_code_4000_does_not_reconnect() -> void:
	await _online()
	var link: Fake.Link = await _open_socket()
	link.code = 4000
	link.current = WebSocketPeer.STATE_CLOSED
	_social.realtime.advance(0.1)
	assert_equal(_social.realtime.status, Realtime.Status.REPLACED, "reemplazada")
	_social.realtime.advance(100.0)
	await _frames(3)
	assert_equal(_links.size(), 1, "no insiste")
	_social.realtime.start()
	await _frames(3)
	assert_equal(_links.size(), 2, "reintento pedido por el jugador")


func test_malformed_data_is_ignored() -> void:
	await _online()
	var link: Fake.Link = await _open_socket()
	for text: String in ["", "no", "[]", "{}", "{\"type\":3}", "{\"type\":\"otra\"}"]:
		link.inbox.append(text)
	_social.realtime.advance(0.1)
	var broken: Array = []
	for change: Array in [["id", "../x"], ["revision", "1"], ["revision", -1], ["laps", 11],
			["participants", 1.5], ["mode", "otro"], ["track", "luna"], ["members", []],
			["members", "x"], ["members", [{"playerId": 3}]], ["status", null]]:
		var group: Dictionary = Fake.group(2)
		group[change[0]] = change[1]
		broken.append(group)
	for group: Variant in broken + ["x", 3, [], {}]:
		_social.handle_message({"type": "group", "group": group})
	assert_true(not _social.in_group(), "grupos rechazados")
	for change: Array in [["host", "a b"], ["port", 70000], ["ticket", "abc"],
			["ticket", null], ["certificate", "x"], ["track", "luna"], ["seat", 16]]:
		var race: Dictionary = Fake.race()
		race[change[0]] = change[1]
		assert_true(SocialData.race(race).is_empty(), "se aceptó %s" % change[0])
	_social.handle_message({"type": "invites", "invites": "x"})
	_social.handle_message({"type": "invites", "invites": [{"id": 1}, 3]})
	assert_true(_social.game_invites.is_empty(), "invitaciones")
	_social.handle_message({"type": "chat", "playerId": Fake.OTHER, "text": 7})
	var named: Dictionary = Fake.group(2, [Fake.member(Fake.ME, "[b]\n\u202E" + "x".repeat(90))])
	_social.handle_message({"type": "group", "group": named})
	assert_true(_social.group["members"][0]["displayName"].length() <= 27, "nombre acotado")
	assert_true(not _social.group["members"][0]["displayName"].contains("\n"), "sin controles")


func test_chat_keeps_100_and_respects_mute_and_disable() -> void:
	await _online()
	_social.handle_message({"type": "group", "group": Fake.group(1)})
	for index: int in 130:
		_social.handle_message({"type": "chat", "playerId": Fake.OTHER, "displayName": "Beto",
				"text": "m%d" % index})
	assert_equal([_social.chat.size(), _social.chat[0]["text"]], [100, "m30"], "límite")
	_social.set_muted(Fake.OTHER, true)
	assert_true(_social.chat.is_empty(), "silenciado")
	_social.set_chat_enabled(false)
	_social.set_muted(Fake.OTHER, false)
	_social.handle_message({"type": "chat", "playerId": Fake.OTHER, "text": "hola"})
	assert_true(_social.chat.is_empty(), "desactivado")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	assert_equal([saved["version"], saved["chat"]], [1.0, false], "guardado")


func test_error_messages_and_cooldown() -> void:
	await _online()
	for code: String in ["invalid_code", "invite_expired", "group_full", "version_mismatch",
			"already_in_group", "group_private", "rate_limited", "not_in_group", "not_leader",
			"group_busy", "not_ready", "group_too_large", "no_capacity", "member_not_found",
			"player_not_found", "already_friends", "request_not_found", "match_not_found",
			"cooldown", "invalid_request", "network"]:
		assert_true(not Social.describe(code).contains(code), "sin mensaje: " + code)
	_http.replies["POST /groups/join"] = [409, {"error": {"code": "group_full"}}]
	assert_true(not await _social.join_code("abc234"), "rechazado")
	assert_equal(_social.message, Social.describe("group_full"))
	assert_equal(_http.last("POST /groups/join")["body"], {"code": "ABC234"}, "mayúsculas")
	assert_true(not await _social.join_code("ab"), "código corto")
	assert_equal(_http.count("POST /groups/join"), 1, "no se envía")
	_http.replies["POST /groups/start"] = [403,
			{"error": {"code": "cooldown", "retryAfterSeconds": 300}}]
	await _social.start_search()
	assert_true(_social.cooldown_seconds() in [299, 300], "espera restante")


func test_both_invite_kinds_and_leaving_the_current_group() -> void:
	_platform.add_invite("s1", "group:tienda")
	await _online()
	_social.handle_message({"type": "invites", "invites": [{"id": "g1",
			"fromDisplayName": "Beto", "expiresAt": "2099-01-01T00:00:00.1234567Z"}]})
	var pending: Array[Dictionary] = _social.pending_invites()
	assert_equal(pending.map(func(entry: Dictionary) -> String: return entry["source"]),
			["game", "store"], "en el mismo lugar")
	_http.replies["POST /groups/join"] = [200, Fake.group(1)]
	assert_true(await _social.accept_invite(pending[0]), "del juego")
	assert_equal(_http.last("POST /groups/join")["body"], {"inviteId": "g1"})
	_http.replies["POST /groups/join"] = [200, Fake.group(3)]
	assert_true(await _social.accept_invite(pending[1]), "de la tienda")
	assert_equal(_http.count("POST /groups/leave"), 1, "sale del anterior")
	assert_equal(_http.last("POST /groups/join")["body"], {"inviteToken": "tienda"})
	assert_true(_social.pending_invites().is_empty(), "consumidas")
	_social.handle_message({"type": "invites", "invites": [{"id": "g2",
			"fromDisplayName": "Beto", "expiresAt": "2020-01-01T00:00:00Z"}]})
	_social.call("_process", 2.0)
	assert_true(_social.pending_invites().is_empty(), "vencida")


func test_store_invite_sends_a_group_token() -> void:
	await _online()
	_http.replies["POST /groups/invite-tokens"] = [201, {"token": "t0k_en-1"}]
	var sent: Array[String] = []
	_platform.sent_invite.connect(func(data: String) -> void: sent.append(data))
	assert_true(await _social.invite_store_friend("beto"), "enviada")
	assert_equal(sent, ["group:t0k_en-1"] as Array[String])


func test_match_is_offered_until_finished() -> void:
	await _online()
	var offered: Array[String] = []
	_social.match_received.connect(func(info: Dictionary) -> void: offered.append(info["id"]))
	_social.handle_message({"type": "match", "match": Fake.race()})
	_social.handle_message({"type": "state", "group": null, "invites": [], "match": Fake.race()})
	assert_equal(offered.size(), 2, "por evento y por estado")
	_social.finish_match(Fake.MATCH_ID)
	_social.handle_message({"type": "match", "match": Fake.race()})
	assert_equal(offered.size(), 2, "ya terminada")
	_http.replies["GET /matches/current"] = [200, {"match": Fake.race()}]
	await _social.rejoin_match()
	assert_equal(offered.size(), 3, "volver a pedido")
