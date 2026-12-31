extends Node
## Flujo en línea: conexión, sala, carrera y resultados. El servidor decide cuándo
## empieza y termina cada carrera.

signal exit_requested
## Tras una partida del backend: volver a la pantalla del grupo.
signal group_requested

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const OnlineSource: GDScript = preload("res://presentation/online_source.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const ConnectScreen: GDScript = preload("res://ui/connect_screen.gd")
const LobbyScreen: GDScript = preload("res://ui/lobby_screen.gd")
const NoticeScreen: GDScript = preload("res://ui/notice_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const NetOverlay: GDScript = preload("res://ui/net_overlay.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
const PlayerMenu: GDScript = preload("res://ui/player_menu.gd")
const Social: GDScript = preload("res://platform/social.gd")

## Tiempo que se sigue viendo la carrera antes de los resultados.
const RESULTS_DELAY: float = 1.5
## Edad a partir de la cual se pide otro pase (vence a los 2 minutos): al empezar a
## conectar y mientras no llega la bienvenida.
const STALE_TICKET_MSEC: int = 60000
const EXPIRING_TICKET_MSEC: int = 90000
const WAITING_TITLE: String = "Carrera"

var options: RaceOptions
var audio: AudioDirector
var settings: GraphicsSettings
var controls: ControlSettings = null
## Null sin tienda.
var social: Social = null
## Partida del backend (platform/social_data.gd); vacía al entrar por dirección y puerto.
var match_info: Dictionary = {}
## Las pruebas lo reemplazan para usar un transporte propio.
var client_factory: Callable = func() -> NetClient: return NetClient.new()
var host: String = "127.0.0.1"
var port: int = NetProtocol.DEFAULT_PORT
## Entra sin pasar por la pantalla de conexión.
var auto_connect: bool = false
## Se marca listo solo, la primera vez.
var auto_ready: bool = false

var client: NetClient = null
var race: RaceView = null

var _screen: Node = null
var _overlay: NetOverlay
var _source: OnlineSource = null
var _track_node: TrackBuilder = null
var _track: TrackDefinition
var _world: SimWorld
var _track_id: String = ""
## Fotogramas de física que faltan para poder consultar la pista recién creada.
var _settling: int = 0
var _rows: Array[Dictionary] = []
var _results_wait: float = -1.0
var _previous_usec: int = 0
var _welcomed: bool = false
var _renewing: bool = false
var _retried_ticket: bool = false
## Ya llegó el resultado de la partida.
var _finished: bool = false
var _table: Array[Dictionary] = []
var _confirm: ChoiceDialog = null


func _ready() -> void:
	_overlay = NetOverlay.new()
	add_child(_overlay)
	_previous_usec = Time.get_ticks_usec()
	if not match_info.is_empty():
		_enter_match()
	elif auto_connect:
		connect_to_server(host, port)
	else:
		_show_connect()


func _exit_tree() -> void:
	if client != null:
		client.leave()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	# Reloj real: el delta del motor se recorta cuando el equipo va cargado.
	var delta: float = (now - _previous_usec) / 1000000.0
	_previous_usec = now
	# La espera de los resultados sigue aunque el servidor ya haya cerrado.
	if _results_wait > 0.0:
		_results_wait -= delta
		if _results_wait <= 0.0:
			_show_results()
	if client == null:
		return
	client.update(delta)
	if client == null:
		return
	_overlay.refresh(client, race != null and _results_wait < 0.0, delta)
	if not match_info.is_empty() and not _welcomed \
			and _ticket_age() > EXPIRING_TICKET_MSEC:
		_refresh_ticket()


## Carrera por dirección y puerto en curso: un aviso no puede interrumpirla solo.
func is_direct_racing() -> bool:
	return match_info.is_empty() and race != null


func _physics_process(_delta: float) -> void:
	if _settling > 0:
		_settling -= 1
		if _settling == 0:
			_track_ready()


func connect_to_server(address: String, server_port: int) -> void:
	host = address
	port = server_port
	_new_client()
	_notice("Conectando", "Conectando con %s:%d..." % [host, port], "Cancelar", false, _leave)
	client.connect_to(host, port, options.category, options.archetype, options.paint)


func _new_client() -> void:
	client = client_factory.call() as NetClient
	client.connection_changed.connect(_on_connection_changed)
	client.lobby_changed.connect(_on_lobby_changed)
	client.race_started.connect(_on_race_started)
	client.result_received.connect(_on_result)
	client.closed.connect(_on_closed)


# La partida no tiene sala: se carga la pista, se marca listo y empieza sola.
func _enter_match() -> void:
	_notice(WAITING_TITLE, "Entrando a la carrera...", "Salir", false, _ask_leave)
	while _renewing:
		await get_tree().process_frame
	if _ticket_age() > STALE_TICKET_MSEC and not await _refresh_ticket():
		_match_lost("La carrera ya terminó.")
		return
	if not is_inside_tree():
		return
	_welcomed = false
	auto_ready = true
	_new_client()
	client.connect_to_match(match_info["host"], match_info["port"], match_info["certificate"],
			match_info["ticket"], options.archetype, options.paint)


func _ticket_age() -> int:
	return Time.get_ticks_msec() - int(match_info.get("received_msec", 0))


func _refresh_ticket() -> bool:
	if _renewing or social == null:
		return false
	_renewing = true
	var ticket: PackedByteArray = await social.renew_ticket(match_info["id"])
	_renewing = false
	# Aunque falle, no se vuelve a pedir enseguida.
	match_info["received_msec"] = Time.get_ticks_msec()
	if ticket.is_empty():
		return false
	match_info["ticket"] = ticket
	if client != null:
		client.set_ticket(ticket)
	return true


func _match_lost(message: String) -> void:
	_finish_match()
	_notice("Conexión cerrada", message, "Volver", true, _exit_match)


func _finish_match() -> void:
	if social != null:
		social.finish_match(match_info["id"])


func _exit_match() -> void:
	if social != null and social.in_group():
		group_requested.emit()
	else:
		exit_requested.emit()


func _show_connect() -> void:
	var screen: ConnectScreen = ConnectScreen.new()
	screen.options = options
	screen.audio = audio
	screen.host = host
	screen.port = port
	screen.connect_requested.connect(connect_to_server)
	screen.back_requested.connect(exit_requested.emit)
	_show(screen)


func _show_lobby() -> void:
	_end_race()
	var screen: LobbyScreen = LobbyScreen.new()
	screen.audio = audio
	screen.client = client
	screen.track_loaded = _track_id == client.track_id and _settling == 0
	screen.ready_changed.connect(client.set_ready)
	screen.leave_requested.connect(_leave)
	_show(screen)


func _on_connection_changed(online: bool) -> void:
	_welcomed = _welcomed or online
	if _finished:
		return
	if not online:
		# En carrera avisa la capa de red; en la sala hace falta otra pantalla.
		if race == null and (_screen is LobbyScreen or _is_waiting()):
			_notice("Reconectando", "Se perdió la conexión con el servidor. Reintentando...",
					"Salir", false, _leave)
		return
	_load_track(client.track_id)
	if client.status == NetClient.Status.LOBBY and race == null and not _screen is ResultsScreen:
		if match_info.is_empty():
			_show_lobby()
		else:
			_show_waiting()


func _is_waiting() -> bool:
	return _screen is NoticeScreen and (_screen as NoticeScreen).title == WAITING_TITLE


func _show_waiting() -> void:
	_notice(WAITING_TITLE, "Esperando a los demás jugadores...", "Salir", false, _ask_leave)


func _on_lobby_changed(_players: Array[Dictionary]) -> void:
	if not match_info.is_empty():
		# Con la carrera en pantalla, volver a la sala significa que ya no existe.
		if _finished:
			return
		if race != null:
			_end_race()
			_match_lost("La carrera terminó mientras no había conexión.")
		elif _welcomed and not _is_waiting():
			_show_waiting()
		return
	# Tras reconectar sin resultado pendiente, la carrera ya no existe.
	if race != null and _results_wait < 0.0:
		_show_lobby()
	elif _screen is LobbyScreen:
		(_screen as LobbyScreen).refresh()
	elif race == null and not _screen is ResultsScreen:
		_show_lobby()


func _on_race_started(info: Dictionary) -> void:
	_end_race()
	# Normalmente ya está cargada desde la sala.
	_load_track(info["track"])
	if _settling > 0:
		await get_tree().physics_frame
		await get_tree().physics_frame
	if client == null or client.status != NetClient.Status.RACING or race != null:
		return
	_show(null)
	_track_node.set_terrain(info["terrain"], info["category"] == VehicleState.Category.GROUND)
	_track_node.visible = true
	_source = OnlineSource.new(client, _world, _track, options.autopilot)
	race = RaceView.new()
	race.options = options
	race.audio = audio
	race.settings = settings
	race.controls = controls
	race.source = _source
	race.quit_requested.connect(_ask_leave)
	add_child(race)


func _on_result(rows: Array[Dictionary]) -> void:
	_table = _result_table(rows)
	if not match_info.is_empty():
		_finished = true
		_close_confirm()
		_finish_match()
	if race == null:
		_show_results()
	else:
		_results_wait = RESULTS_DELAY


func _on_closed(reason: String) -> void:
	client = null
	# Tras el resultado, el servidor de la partida se cierra: no es un error.
	if _finished or reason == "left":
		if reason == "left":
			_end_race()
		return
	_end_race()
	_close_confirm()
	if match_info.is_empty():
		_notice("Conexión cerrada", NoticeScreen.closed_message(reason), "Volver", true,
				_show_connect)
		return
	# Pase vencido antes de entrar: se pide otro, una vez.
	if reason == "invalid_ticket" and not _welcomed and not _retried_ticket:
		_retried_ticket = true
		match_info["received_msec"] = Time.get_ticks_msec() - STALE_TICKET_MSEC - 1
		_enter_match()
		return
	# La carrera puede seguir: el grupo permite volver a intentarlo.
	_notice("Conexión cerrada", NoticeScreen.closed_message(reason), "Volver", true,
			_exit_match)


# El resultado trae solo números; los nombres vienen de la partida.
func _result_table(rows: Array[Dictionary]) -> Array[Dictionary]:
	var info: Dictionary = client.race_info
	var table: Array[Dictionary] = []
	for row: Dictionary in rows:
		var participant: Dictionary = info["participants"][row["id"]]
		var ticks: int = row["finish_tick"] - info["countdown_ticks"]
		var entry: Dictionary = {
			"position": row["position"],
			"paint": participant["color"],
			"player": row["id"] == client.my_id,
			"bot": row["bot"] and row["id"] != client.my_id,
			"vehicle": VehicleModels.vehicle_name(info["category"], participant["archetype"]),
			"seconds": ticks * SimClock.TICK_DELTA if row["finish_tick"] >= 0 else -1.0,
		}
		if not match_info.is_empty():
			entry["name"] = "BOT"
			entry["player_id"] = ""
			entry["bot"] = false
			for player: Dictionary in match_info["players"]:
				if player["seat"] == row["id"]:
					entry["name"] = player["displayName"]
					entry["player_id"] = player["playerId"]
		table.append(entry)
	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["position"] < b["position"])
	return table


func _show_results() -> void:
	_end_race()
	var screen: ResultsScreen = ResultsScreen.new()
	screen.rows = _table
	screen.audio = audio
	if match_info.is_empty():
		screen.repeat_text = "Volver a la sala"
		screen.change_text = "Salir"
		screen.repeat_requested.connect(_show_lobby)
		screen.change_requested.connect(_leave)
	else:
		var grouped: bool = social != null and social.in_group()
		screen.repeat_text = "Volver al grupo" if grouped else "Continuar"
		screen.change_text = "Menú principal"
		screen.repeat_requested.connect(_leave_match.bind(true))
		screen.change_requested.connect(_leave_match.bind(false))
		screen.player_selected.connect(_open_player)
	_show(screen)


func _open_player(row: Dictionary) -> void:
	if social != null:
		PlayerMenu.open(self, social, audio, row["player_id"], row["name"], [],
				match_info["id"])


func _leave_match(to_group: bool) -> void:
	if client != null:
		client.leave()
	client = null
	if to_group:
		_exit_match()
	else:
		exit_requested.emit()


func _end_race() -> void:
	_results_wait = -1.0
	if race == null:
		return
	audio.stop_race_sounds()
	remove_child(race)
	race.queue_free()
	race = null
	_source.close()
	_source = null
	_track_node.visible = false


# Salir de una pública cuenta como abandono: se confirma.
func _ask_leave() -> void:
	if match_info.get("mode") != "public" or _finished:
		_leave()
		return
	if _confirm != null and is_instance_valid(_confirm) and _confirm.is_inside_tree():
		return
	_confirm = ChoiceDialog.new()
	_confirm.title = "¿Salir de la carrera?"
	_confirm.message = "Es una partida pública: salir cuenta como abandono."
	_confirm.audio = audio
	_confirm.cancel = func() -> void: pass
	_confirm.choices = [
		{"text": "Seguir en la carrera", "primary": true, "action": Callable()},
		{"text": "Salir", "action": _leave},
	]
	add_child(_confirm)


func _close_confirm() -> void:
	if _confirm != null and is_instance_valid(_confirm):
		_confirm.close()
	_confirm = null


func _leave() -> void:
	if client != null:
		client.leave()
	_end_race()
	client = null
	if match_info.is_empty():
		exit_requested.emit()
		return
	_finish_match()
	_exit_match()


# La pista se carga antes de marcarse listo: hacerlo al empezar provoca un salto de reloj.
func _load_track(id: String) -> void:
	if id == _track_id:
		return
	if _track_node != null:
		remove_child(_track_node)
		_track_node.queue_free()
	_track_id = id
	_track_node = TrackRegistry.scene(id).instantiate()
	_track_node.visible = false
	add_child(_track_node)
	_track = _track_node.build()
	_track.prepare()
	_world = _track_node.create_world()
	_track_node.add_lighting()
	_settling = 2


func _track_ready() -> void:
	if client == null:
		return
	if _screen is LobbyScreen:
		(_screen as LobbyScreen).track_loaded = true
	if auto_ready:
		auto_ready = false
		client.set_ready(true)


func _notice(title: String, message: String, button: String, error: bool,
		action: Callable) -> void:
	var screen: NoticeScreen = NoticeScreen.new()
	screen.title = title
	screen.message = message
	screen.button_text = button
	screen.is_error = error
	screen.dismissed.connect(action)
	_show(screen)


func _show(screen: Node) -> void:
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	if screen != null:
		add_child(screen)
