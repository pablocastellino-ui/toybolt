extends "res://tests/base_test.gd"
## Flujo del juego con grupos: partida entrante, pase vencido, abandono y resultados.

const Stubs: GDScript = preload("res://tests/platform_stubs.gd")
const Fake: GDScript = preload("res://tests/social_stubs.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const Game: GDScript = preload("res://presentation/game.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const OnlineSession: GDScript = preload("res://presentation/online_session.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const MenuScreen: GDScript = preload("res://ui/menu_screen.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const GroupScreen: GDScript = preload("res://ui/group_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var _nodes: Array[Node] = []
var _http: Fake.Http
var _account: Account
var _certificate: String = ""


func after_each() -> void:
	(Engine.get_main_loop() as SceneTree).paused = false
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


func _online() -> void:
	_http = Fake.Http.new()
	_account = Account.new()
	_account.setup(Stubs.Platform.new(), _http, "http://127.0.0.1:5080")
	_account.social.settings_path = "user://test_social.json"
	_add(_account)
	await _account.connect_account()
	await _frames(3)


func _game() -> Game:
	await _online()
	var game: Game = _add(Game.new()) as Game
	game.set("_account", _account)
	game.bind_social()
	game.show_menu()
	# Sin compilar sombreadores antes de cada carrera.
	game.set("_prepared", game.get("_settings").shader_key() + ["test_track"])
	game.get("_options").track_id = "test_track"
	await _frames(2)
	return game


# Con un certificado válido; nadie escucha en el puerto.
func _race(mode: String = "private") -> Dictionary:
	if _certificate.is_empty():
		var crypto := Crypto.new()
		Engine.print_error_messages = false
		_certificate = crypto.generate_self_signed_certificate(crypto.generate_rsa(2048),
				"CN=" + NetEnetTransport.TLS_NAME, "20200101000000",
				"20490101000000").save_to_string()
		Engine.print_error_messages = true
	var race: Dictionary = Fake.race(mode, PackedByteArray(), _certificate)
	race["port"] = 1
	return race


func _screen(game: Game) -> Node:
	return game.get("_screen")


func _dialog(parent: Node) -> ChoiceDialog:
	for child: Node in parent.get_children():
		if child is ChoiceDialog:
			return child
	return null


func test_match_in_a_menu_enters_once() -> void:
	var game: Game = await _game()
	_account.social.handle_message({"type": "match", "match": _race()})
	await _frames(3)
	var session: Node = _screen(game)
	assert_true(session is OnlineSession, "entra")
	assert_equal(session.get("match_info").get("id"), Fake.MATCH_ID)
	_account.social.handle_message({"type": "state", "group": null, "invites": [],
			"match": _race()})
	await _frames(2)
	assert_true(_screen(game) == session, "ya está en esa partida")


func test_match_during_an_offline_race_asks_first() -> void:
	var game: Game = await _game()
	game.start_race()
	await _frames(3)
	var race: Node = _screen(game)
	assert_true(race is RaceView, "carrera sin conexión")
	_account.social.handle_message({"type": "match", "match": _race()})
	await _frames(2)
	assert_true(_screen(game) == race and _tree().paused, "no se interrumpe")
	var prompt: ChoiceDialog = game.get("_prompt")
	assert_equal(prompt.buttons.map(func(button: Button) -> String: return button.text),
			["Entrar", "Quedarme"])
	prompt.buttons[1].pressed.emit()
	await _frames(2)
	assert_true(_screen(game) == race and not _tree().paused, "se queda")
	_account.social.handle_message({"type": "match", "match": _race()})
	await _frames(2)
	assert_true(game.get("_prompt") == null, "quedarse cuenta como salir")


func test_accepting_the_prompt_enters_the_race() -> void:
	var game: Game = await _game()
	game.start_race()
	await _frames(3)
	_account.social.handle_message({"type": "match", "match": _race()})
	await _frames(2)
	(game.get("_prompt") as ChoiceDialog).buttons[0].pressed.emit()
	await _frames(3)
	assert_true(_screen(game) is OnlineSession and not _tree().paused, "entra")


func _session(match_info: Dictionary) -> OnlineSession:
	var audio: AudioDirector = _add(AudioDirector.new()) as AudioDirector
	var session: OnlineSession = OnlineSession.new()
	session.options = RaceOptions.new()
	session.audio = audio
	session.social = _account.social
	session.match_info = match_info
	_add(session)
	return session


func test_expired_ticket_is_renewed_once() -> void:
	await _online()
	var fresh := PackedByteArray()
	fresh.resize(NetTicket.SIZE)
	fresh.fill(9)
	var path: String = "POST /matches/%s/ticket" % Fake.MATCH_ID
	_http.replies[path] = [200, {"ticket": Marshalls.raw_to_base64(fresh)}]
	_account.social.handle_message({"type": "match", "match": _race()})
	var info: Dictionary = _account.social.match_info.duplicate()
	info["received_msec"] = Time.get_ticks_msec() - 100000
	var session: OnlineSession = _session(info)
	await _frames(4)
	assert_equal(_http.count(path), 1, "se pide antes de conectar")
	assert_equal(session.match_info["ticket"], fresh, "se usa")
	session.client.leave()
	session.client = null
	session.call("_on_closed", "invalid_ticket")
	await _frames(4)
	assert_equal(_http.count(path), 2, "tras el rechazo")
	assert_true(session.client != null, "reintenta")
	_http.replies[path] = [404, {"error": {"code": "match_not_found"}}]
	session.client.leave()
	session.client = null
	session.call("_on_closed", "invalid_ticket")
	await _frames(4)
	assert_equal(_http.count(path), 2, "un solo reintento")


func test_leaving_a_public_race_asks_first() -> void:
	await _online()
	var session: OnlineSession = _session({})
	session.match_info = Social.SocialData.race(_race("public"))
	var left: Array[bool] = []
	session.exit_requested.connect(func() -> void: left.append(true))
	session.call("_ask_leave")
	await _frames(2)
	var dialog: ChoiceDialog = _dialog(session)
	assert_true(dialog != null and left.is_empty(), "confirma")
	dialog.buttons[0].pressed.emit()
	await _frames(2)
	assert_true(left.is_empty(), "sigue")
	session.call("_ask_leave")
	await _frames(2)
	_dialog(session).buttons[1].pressed.emit()
	await _frames(2)
	assert_equal(left.size(), 1, "sale")


func test_results_name_players_and_mark_bots() -> void:
	await _online()
	var info: Dictionary = Social.SocialData.race(_race())
	var session: OnlineSession = _session({})
	session.match_info = info
	session.client = NetClient.new()
	session.client.my_id = 0
	var participant: Dictionary = {"archetype": 0, "color": 0}
	session.client.race_info = {"category": VehicleState.Category.GROUND,
			"participants": [participant, participant, participant],
			"countdown_ticks": 180}
	var rows: Array[Dictionary] = []
	for id: int in 3:
		rows.append({"id": id, "position": id + 1, "finish_tick": 600, "bot": id == 2})
	session.call("_on_result", rows)
	await _frames(2)
	var screen: ResultsScreen = session.get("_screen")
	assert_equal(screen.rows.map(func(row: Dictionary) -> String: return row["name"]),
			["Ana", "Beto", "BOT"])
	assert_equal(screen.rows[1]["player_id"], Fake.OTHER)
	assert_true(not _account.social.match_info.has("id"), "no se vuelve a entrar")
	session.call("_on_closed", "server_closed")
	await _frames(2)
	assert_true(session.get("_screen") is ResultsScreen, "el cierre no tapa los resultados")


func test_group_screen_reflects_the_group() -> void:
	await _online()
	var audio: AudioDirector = _add(AudioDirector.new()) as AudioDirector
	var screen: GroupScreen = GroupScreen.new()
	screen.social = _account.social
	screen.options = RaceOptions.new()
	screen.audio = audio
	_add(screen)
	await _frames(3)
	assert_true(not (screen.get("_full") as Control).visible, "sin grupo")
	var members: Array = [Fake.member(Fake.ME, "Ana"), Fake.member(Fake.OTHER, "[b]Beto")]
	_account.social.handle_message({"type": "group", "group": Fake.group(1, members)})
	_account.social.handle_message({"type": "chat", "playerId": Fake.OTHER,
			"displayName": "Beto", "text": "[url=x]hola[/url]"})
	await _frames(3)
	assert_true((screen.get("_full") as Control).visible, "con grupo")
	var log: RichTextLabel = screen.get("_chat_log")
	assert_equal(log.get_parsed_text(), "Beto: [url=x]hola[/url]", "sin BBCode")
	var focused: Control = screen.get_viewport().gui_get_focus_owner()
	assert_true(focused == screen.get("_ready_button"), "foco inicial")


func test_without_store_group_and_shop_are_disabled() -> void:
	var game: Game = _add(Game.new()) as Game
	await _frames(3)
	assert_true(game.get("_account") == null and _screen(game) is MenuScreen, "menú")
	var menu: MenuScreen = _screen(game)
	for id: String in ["private", "store", "friends"]:
		assert_true(menu.buttons[id].disabled, id)


# La pantalla que se retira sigue recibiendo avisos hasta el final del fotograma: un error
# aquí lo detecta tools/check.ps1.
func test_changing_screens_ignores_the_old_one() -> void:
	var game: Game = await _game()
	game.show_group()
	assert_equal(_screen(game).get_script(), Game.GroupScreen, "grupo")
	game.show_friends()
	_account.social.handle_message({"type": "group", "group": null})
	assert_equal(_screen(game).get_script(), Game.FriendsScreen, "amigos")
	game.show_store()
	_account.changed.emit()
	game.show_setup()
	_account.changed.emit()
	assert_equal(_screen(game).get_script(), Game.SetupScreen, "preparación")
	game.show_menu()
	_account.social.handle_message({"type": "group", "group": null})
	game.show_setup()
	_account.changed.emit()
	_account.social.handle_message({"type": "group", "group": null})
	game.show_menu()
	assert_equal(_screen(game).get_script(), Game.MenuScreen, "menú")
	await _frames(2)


func test_skipping_to_the_results_completes_the_race() -> void:
	var game: Game = await _game()
	game.start_race()
	await _frames(3)
	var race: RaceView = _screen(game) as RaceView
	# El jugador ya llegó y faltan los demás.
	var state: RaceState = race.source.state
	state.phase = RaceState.Phase.RUNNING
	state.tick = 500
	state.finish_deadline = 700
	state.vehicles[race.source.player_id].finish_tick = 300
	assert_true(race.can_skip(), "puede pasar a los resultados")
	race.skip()
	assert_true(not race.can_skip(), "una sola vez")
	var limit: int = Time.get_ticks_msec() + 5000
	while _screen(game) == race and Time.get_ticks_msec() < limit:
		await _frames(1)
	assert_true(_screen(game) is ResultsScreen, "muestra los resultados")
	assert_equal(state.tick, 700, "completa la cuenta final")
