extends Node
## Flujo en línea: conexión, sala, carrera y resultados. El servidor decide cuándo
## empieza y termina cada carrera.

signal exit_requested

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const OnlineSource: GDScript = preload("res://presentation/online_source.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const ConnectScreen: GDScript = preload("res://ui/connect_screen.gd")
const LobbyScreen: GDScript = preload("res://ui/lobby_screen.gd")
const NoticeScreen: GDScript = preload("res://ui/notice_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const NetOverlay: GDScript = preload("res://ui/net_overlay.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Account: GDScript = preload("res://platform/account.gd")

## Tiempo que se sigue viendo la carrera antes de los resultados.
const RESULTS_DELAY: float = 1.5

var options: RaceOptions
var audio: AudioDirector
var settings: GraphicsSettings
## Null sin tienda.
var account: Account = null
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


func _ready() -> void:
	_overlay = NetOverlay.new()
	add_child(_overlay)
	_previous_usec = Time.get_ticks_usec()
	if auto_connect:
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
	if client == null:
		return
	client.update(delta)
	if client == null:
		return
	_overlay.refresh(client, race != null and _results_wait < 0.0, delta)
	if _results_wait > 0.0:
		_results_wait -= delta
		if _results_wait <= 0.0:
			_show_results()


func _physics_process(_delta: float) -> void:
	if _settling > 0:
		_settling -= 1
		if _settling == 0:
			_track_ready()


func connect_to_server(address: String, server_port: int) -> void:
	host = address
	port = server_port
	client = NetClient.new()
	client.connection_changed.connect(_on_connection_changed)
	client.lobby_changed.connect(_on_lobby_changed)
	client.race_started.connect(_on_race_started)
	client.result_received.connect(_on_result)
	client.closed.connect(_on_closed)
	_notice("Conectando", "Conectando con %s:%d..." % [host, port], "Cancelar", false, _leave)
	client.connect_to(host, port, options.category, options.archetype, options.paint)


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
	screen.account = account
	screen.host = host
	screen.port = port
	screen.track_loaded = _track_id == client.track_id and _settling == 0
	screen.ready_changed.connect(client.set_ready)
	screen.leave_requested.connect(_leave)
	_show(screen)


func _on_connection_changed(online: bool) -> void:
	if not online:
		# En carrera avisa la capa de red; en la sala hace falta otra pantalla.
		if race == null and _screen is LobbyScreen:
			_notice("Reconectando", "Se perdió la conexión con el servidor. Reintentando...",
					"Salir", false, _leave)
		return
	_load_track(client.track_id)
	if client.status == NetClient.Status.LOBBY and race == null and not _screen is ResultsScreen:
		_show_lobby()


func _on_lobby_changed(_players: Array[Dictionary]) -> void:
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
	_track_node.visible = true
	_source = OnlineSource.new(client, _world, _track, options.autopilot)
	race = RaceView.new()
	race.options = options
	race.audio = audio
	race.settings = settings
	race.source = _source
	race.quit_requested.connect(_leave)
	add_child(race)


func _on_result(rows: Array[Dictionary]) -> void:
	_rows = rows
	if race == null:
		_show_results()
	else:
		_results_wait = RESULTS_DELAY


func _on_closed(reason: String) -> void:
	_end_race()
	client = null
	if reason != "left":
		_notice("Conexión cerrada", NoticeScreen.closed_message(reason), "Volver", true,
				_show_connect)


func _show_results() -> void:
	var info: Dictionary = client.race_info
	var table: Array[Dictionary] = []
	for row: Dictionary in _rows:
		var participant: Dictionary = info["participants"][row["id"]]
		var archetype: String = RaceOptions.RaceSetup.ARCHETYPES[participant["archetype"]]
		var ticks: int = row["finish_tick"] - info["countdown_ticks"]
		table.append({
			"position": row["position"],
			"paint": participant["color"],
			"player": row["id"] == client.my_id,
			"bot": row["bot"] and row["id"] != client.my_id,
			"archetype": RaceOptions.ARCHETYPE_NAMES[archetype],
			"seconds": ticks * SimClock.TICK_DELTA if row["finish_tick"] >= 0 else -1.0,
		})
	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["position"] < b["position"])
	_end_race()
	var screen: ResultsScreen = ResultsScreen.new()
	screen.rows = table
	screen.audio = audio
	screen.repeat_text = "Volver a la sala"
	screen.change_text = "Salir"
	screen.repeat_requested.connect(_show_lobby)
	screen.change_requested.connect(_leave)
	_show(screen)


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


func _leave() -> void:
	if client != null:
		client.leave()
	_end_race()
	client = null
	exit_requested.emit()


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
