extends Node
## Flujo del juego: menú principal, preparación de un jugador, carrera y resultados; desde el
## menú, en línea, grupo, tienda y opciones.
## Argumentos tras "--": --autopilot --category=ground|air|space --track=ID --drive-test
## --mode=race|battle (también "--mode battle"; un --track de arena implica batalla)
## --start (empieza la partida sin pasar por el menú)
## --connect=HOST:PUERTO (entra directo en línea) --ready (se marca listo solo)
## --bench (mide el dibujo; el resto de los argumentos son los de tools/visual_bench.gd)
## --store=fake|fake2 (tienda de prueba) --store-user=ana|beto|carla --store-url=URL
## --api-url=URL

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const MenuScreen: GDScript = preload("res://ui/menu_screen.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const OnlineSession: GDScript = preload("res://presentation/online_session.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const OptionsScreen: GDScript = preload("res://ui/options_screen.gd")
const LoadingScreen: GDScript = preload("res://ui/loading_screen.gd")
const StoreScreen: GDScript = preload("res://ui/store_screen.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const GroupScreen: GDScript = preload("res://ui/group_screen.gd")
const FriendsScreen: GDScript = preload("res://ui/friends_screen.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
## Tiempo desde el arranque en que una invitación de tienda pendiente se ofrece sola.
const STARTUP_OFFER_MSEC: int = 15000
const STORE_ARGUMENTS: Array[String] = ["--store=", "--store-user=", "--store-url=", "--api-url="]
const DRIVE_TEST: String = "res://presentation/main_drive_test.tscn"
const BENCH: String = "res://tools/visual_bench.tscn"

var _options: RaceOptions = RaceOptions.new()
var _settings: GraphicsSettings = GraphicsSettings.new()
var _controls: ControlSettings = ControlSettings.new()
var _audio: AudioDirector
var _screen: Node
## Entrada del menú desde la que se abrió el grupo.
var _group_entry: String = "friends"
## Ajustes con los que ya se compilaron los sombreadores.
var _prepared: Array = []
var _address: String = "127.0.0.1"
var _port: int = NetProtocol.DEFAULT_PORT
var _auto_connect: bool = false
var _auto_ready: bool = false
## Null sin --store=fake.
var _account: Account = null
## Aviso de una partida o de una invitación, encima de la pantalla.
var _prompt: ChoiceDialog = null
var _prompt_match: String = ""
var _was_paused: bool = false
## Partida de la pantalla actual.
var _match_id: String = ""
var _offer_until: int = 0
## Entra un instante a una partida rechazada para que el servidor lo cuente como salida.
var _decliner: NetClient = null


func _ready() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.has("--drive-test"):
		add_child((load(DRIVE_TEST) as PackedScene).instantiate())
		return
	# El juego exportado no puede abrir otra escena desde la línea de comandos.
	if arguments.has("--bench"):
		add_child((load(BENCH) as PackedScene).instantiate())
		return
	var start_now: bool = false
	for argument: String in _joined_mode(arguments):
		if argument == "--autopilot":
			_options.autopilot = true
		elif argument == "--category=air":
			_options.category = VehicleState.Category.AIR
		elif argument == "--category=space":
			_options.category = VehicleState.Category.SPACE
		elif argument.begins_with("--track=") \
				and _options.choose_track(argument.trim_prefix("--track=")):
			pass
		elif argument == "--mode=battle":
			_options.set_mode(RaceConfig.Mode.BATTLE)
		elif argument == "--mode=race":
			_options.set_mode(RaceConfig.Mode.RACE)
		elif argument == "--start":
			start_now = true
		elif argument == "--ready":
			_auto_ready = true
		elif argument.begins_with("--connect="):
			_parse_connect(argument.trim_prefix("--connect="))
		elif argument != "--category=ground" and argument != "--store=fake" \
				and argument != "--store=fake2" and not _is_store_value(argument):
			push_warning("Argumento desconocido: %s" % argument)
	_settings.load_saved()
	_controls.load_saved()
	_controls.apply()
	_audio = AudioDirector.new()
	add_child(_audio)
	_account = Account.from_arguments(arguments)
	if _account != null:
		add_child(_account)
	bind_social()
	if _auto_connect:
		start_online()
	elif start_now:
		start_race()
	else:
		show_menu()


# "--mode battle" se trata como "--mode=battle".
static func _joined_mode(arguments: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	var index: int = 0
	while index < arguments.size():
		if arguments[index] == "--mode" and index + 1 < arguments.size():
			result.append("--mode=" + arguments[index + 1])
			index += 1
		else:
			result.append(arguments[index])
		index += 1
	return result


func _is_store_value(argument: String) -> bool:
	return STORE_ARGUMENTS.any(func(prefix: String) -> bool:
		return prefix != "--store=" and argument.begins_with(prefix))


func bind_social() -> void:
	var social: Social = _social()
	if social == null:
		return
	_offer_until = Time.get_ticks_msec() + STARTUP_OFFER_MSEC
	social.match_received.connect(_on_match)
	social.match_finished.connect(_on_match_finished)
	social.invites_changed.connect(_offer_startup_invite)
	_account.changed.connect(_offer_startup_invite)


func _social() -> Social:
	return null if _account == null else _account.social


func _process(delta: float) -> void:
	if _decliner != null:
		_decliner.update(delta)


func show_menu(focus: String = "solo") -> void:
	var screen: MenuScreen = MenuScreen.new()
	screen.options = _options
	screen.audio = _audio
	screen.account = _account
	screen.focus_entry = focus
	screen.race_setup_requested.connect(show_setup)
	screen.online_requested.connect(start_online)
	screen.group_requested.connect(func(from: String) -> void:
		_group_entry = from
		show_group())
	screen.store_requested.connect(show_store)
	screen.options_requested.connect(show_options)
	screen.invite_accepted.connect(accept_invite)
	_show(screen)


func show_setup() -> void:
	var screen: SetupScreen = SetupScreen.new()
	screen.options = _options
	screen.audio = _audio
	screen.race_requested.connect(start_race)
	screen.closed.connect(show_menu)
	_show(screen)


func show_options() -> void:
	var screen: OptionsScreen = OptionsScreen.new()
	screen.settings = _settings
	screen.controls = _controls
	screen.audio = _audio
	screen.closed.connect(show_menu.bind("options"))
	_show(screen)


func show_store() -> void:
	var screen: StoreScreen = StoreScreen.new()
	screen.account = _account
	screen.audio = _audio
	screen.closed.connect(show_menu.bind("store"))
	_show(screen)


func show_group() -> void:
	var screen: GroupScreen = GroupScreen.new()
	screen.social = _social()
	screen.options = _options
	screen.audio = _audio
	screen.closed.connect(func() -> void: show_menu(_group_entry))
	screen.friends_requested.connect(show_friends)
	screen.invite_accepted.connect(accept_invite)
	_show(screen)


func show_friends() -> void:
	var screen: FriendsScreen = FriendsScreen.new()
	screen.account = _account
	screen.social = _social()
	screen.audio = _audio
	screen.closed.connect(show_group)
	_show(screen)


## Estando en un grupo, pide confirmar que se sale de él.
func accept_invite(entry: Dictionary) -> void:
	if not _social().in_group():
		_join_invite(entry)
		return
	_open_prompt("Ya estás en un grupo",
			"Si aceptas la invitación de %s, sales de tu grupo actual." % entry["name"], [
		{"text": "Seguir en mi grupo", "primary": true, "action": Callable()},
		{"text": "Salir y aceptar", "action": _join_invite.bind(entry)},
	])


func _join_invite(entry: Dictionary) -> void:
	await _social().accept_invite(entry)
	# Mientras tanto pudo empezar una carrera.
	if _screen is MenuScreen or _screen is SetupScreen or _screen is GroupScreen:
		show_group()


# RF-42: al abrir el juego desde una invitación, se ofrece enseguida.
func _offer_startup_invite() -> void:
	if Time.get_ticks_msec() > _offer_until or _prompt != null or not _account.is_online() \
			or not (_screen is MenuScreen or _screen is SetupScreen):
		return
	for entry: Dictionary in _social().pending_invites():
		if entry["source"] == "store":
			_offer_until = 0
			_open_prompt("Invitación", "%s te invita a su grupo." % entry["name"], [
				{"text": "Aceptar", "primary": true, "action": accept_invite.bind(entry)},
				{"text": "Rechazar", "action": _social().reject_invite.bind(entry)},
				{"text": "Después", "action": Callable()},
			])
			return


func _on_match(match_info: Dictionary) -> void:
	if match_info["id"] == _match_id or match_info["id"] == _prompt_match:
		return
	# Una carrera sin conexión o directa no se interrumpe sin preguntar.
	var offline: bool = _screen is RaceView
	var direct: bool = _screen is OnlineSession and (_screen as OnlineSession).is_direct_racing()
	if not offline and not direct:
		start_match(match_info)
		return
	_close_prompt()
	_was_paused = get_tree().paused
	_open_prompt("Tu grupo empieza una carrera",
			"Si te quedas aquí, cuenta como salir de la partida.", [
		{"text": "Entrar", "primary": true, "action": _enter_pending.bind(match_info)},
		{"text": "Quedarme", "action": _decline.bind(match_info)},
	], direct, 0.8)
	_prompt_match = match_info["id"]
	# La carrera sin conexión espera; Esc y B no eligen por el jugador.
	_prompt.cancel = Callable()
	if offline:
		get_tree().paused = true


func _enter_pending(match_info: Dictionary) -> void:
	_prompt = null
	_prompt_match = ""
	start_match(match_info)


func _on_match_finished(match_id: String) -> void:
	if match_id == _prompt_match:
		_close_prompt()


func start_match(match_info: Dictionary) -> void:
	_close_prompt()
	_match_id = match_info["id"]
	if _load_first(start_match.bind(match_info), match_info["track"]):
		return
	var session: OnlineSession = _online_session()
	session.social = _social()
	session.match_info = match_info
	session.group_requested.connect(show_group)
	_show(session)


func _decline(match_info: Dictionary) -> void:
	_prompt = null
	_prompt_match = ""
	get_tree().paused = _was_paused
	_social().finish_match(match_info["id"])
	_decliner = NetClient.new()
	_decliner.connection_changed.connect(func(online: bool) -> void:
		if online:
			_decliner.leave.call_deferred())
	_decliner.closed.connect(func(_reason: String) -> void:
		set.call_deferred("_decliner", null))
	_decliner.connect_to_match(match_info["host"], match_info["port"],
			match_info["certificate"], match_info["ticket"], _options.archetype, _options.paint)


func _open_prompt(title: String, message: String, choices: Array[Dictionary],
		banner: bool = false, focus_delay: float = 0.0) -> void:
	_close_prompt()
	_prompt = ChoiceDialog.new()
	_prompt.title = title
	_prompt.message = message
	_prompt.audio = _audio
	_prompt.banner = banner
	_prompt.focus_delay = focus_delay
	_prompt.choices = choices
	_prompt.cancel = func() -> void: _prompt = null
	for choice: Dictionary in choices:
		var action: Callable = choice["action"]
		choice["action"] = func() -> void:
			_prompt = null
			if action.is_valid():
				action.call()
	add_child(_prompt)


func _close_prompt() -> void:
	if _prompt != null and is_instance_valid(_prompt):
		_prompt.close()
		if not _prompt_match.is_empty():
			get_tree().paused = _was_paused
	_prompt = null
	_prompt_match = ""


func start_race() -> void:
	if _load_first(start_race):
		return
	_options.race_seed = int(Time.get_unix_time_from_system()) + Time.get_ticks_msec()
	var race: RaceView = RaceView.new()
	race.options = _options
	race.audio = _audio
	race.settings = _settings
	race.controls = _controls
	race.finished.connect(show_results)
	race.restart_requested.connect(start_race)
	race.quit_requested.connect(show_menu)
	_show(race)


func start_online() -> void:
	if _load_first(start_online):
		return
	var session: OnlineSession = _online_session()
	session.host = _address
	session.port = _port
	session.auto_connect = _auto_connect
	session.auto_ready = _auto_ready
	_auto_connect = false
	_match_id = ""
	_show(session)


func _online_session() -> OnlineSession:
	var session: OnlineSession = OnlineSession.new()
	session.options = _options
	session.audio = _audio
	session.settings = _settings
	session.controls = _controls
	session.exit_requested.connect(show_menu.bind("online"))
	return session


## Si hace falta, muestra la pantalla de carga y sigue con `next`. Cambiar la calidad obliga a
## compilar otra vez.
func _load_first(next: Callable, track_id: String = "") -> bool:
	var id: String = _options.track_id if track_id.is_empty() else track_id
	# Cada pista compila sus sombreadores.
	var needed: Array = _settings.shader_key() + [id]
	if _prepared == needed:
		return false
	var screen: LoadingScreen = LoadingScreen.new()
	screen.audio = _audio
	screen.settings = _settings
	screen.track_id = id
	screen.finished.connect(func() -> void:
		_prepared = needed
		next.call())
	_show(screen)
	return true


func _parse_connect(value: String) -> void:
	var parts: PackedStringArray = value.rsplit(":", true, 1)
	if parts.size() != 2 or parts[0].is_empty() or not parts[1].is_valid_int() \
			or parts[1].to_int() < 1 or parts[1].to_int() > 65535:
		push_warning("Se esperaba --connect=host:puerto")
		return
	_address = parts[0]
	_port = parts[1].to_int()
	_auto_connect = true


func show_results(rows: Array[Dictionary]) -> void:
	var screen: ResultsScreen = ResultsScreen.new()
	screen.rows = rows
	screen.audio = _audio
	screen.repeat_requested.connect(start_race)
	screen.change_requested.connect(show_setup)
	_show(screen)


func _show(screen: Node) -> void:
	_close_prompt()
	get_tree().paused = false
	if screen is MenuScreen or screen is SetupScreen or screen is GroupScreen \
			or screen is FriendsScreen:
		_match_id = ""
	if _screen != null:
		_audio.stop_race_sounds()
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	add_child(screen)
