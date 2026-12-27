extends Node
## Flujo del juego: preparación, opciones, carrera y resultados.
## Argumentos tras "--": --autopilot --category=ground|air --track=ID --drive-test
## --connect=HOST:PUERTO (entra directo en línea) --ready (se marca listo solo)
## --bench (mide el dibujo; el resto de los argumentos son los de tools/visual_bench.gd)

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const OnlineSession: GDScript = preload("res://presentation/online_session.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const OptionsScreen: GDScript = preload("res://ui/options_screen.gd")
const LoadingScreen: GDScript = preload("res://ui/loading_screen.gd")
const DRIVE_TEST: String = "res://presentation/main_drive_test.tscn"
const BENCH: String = "res://tools/visual_bench.tscn"

var _options: RaceOptions = RaceOptions.new()
var _settings: GraphicsSettings = GraphicsSettings.new()
var _audio: AudioDirector
var _screen: Node
## Ajustes con los que ya se compilaron los sombreadores.
var _prepared: Array = []
var _address: String = "127.0.0.1"
var _port: int = NetProtocol.DEFAULT_PORT
var _auto_connect: bool = false
var _auto_ready: bool = false


func _ready() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.has("--drive-test"):
		add_child((load(DRIVE_TEST) as PackedScene).instantiate())
		return
	# El juego exportado no puede abrir otra escena desde la línea de comandos.
	if arguments.has("--bench"):
		add_child((load(BENCH) as PackedScene).instantiate())
		return
	for argument: String in arguments:
		if argument == "--autopilot":
			_options.autopilot = true
		elif argument == "--category=air":
			_options.category = VehicleState.Category.AIR
		elif argument.begins_with("--track=") \
				and TrackRegistry.SCENES.has(argument.trim_prefix("--track=")):
			_options.track_id = argument.trim_prefix("--track=")
		elif argument == "--ready":
			_auto_ready = true
		elif argument.begins_with("--connect="):
			_parse_connect(argument.trim_prefix("--connect="))
		elif argument != "--category=ground":
			push_warning("Argumento desconocido: %s" % argument)
	_settings.load_saved()
	_audio = AudioDirector.new()
	add_child(_audio)
	if _auto_connect:
		start_online()
	else:
		show_setup()


func show_setup(focus_options: bool = false) -> void:
	var screen: SetupScreen = SetupScreen.new()
	screen.options = _options
	screen.audio = _audio
	screen.focus_options = focus_options
	screen.options_requested.connect(show_options)
	screen.race_requested.connect(start_race)
	screen.online_requested.connect(start_online)
	_show(screen)


func show_options() -> void:
	var screen: OptionsScreen = OptionsScreen.new()
	screen.settings = _settings
	screen.audio = _audio
	screen.closed.connect(show_setup.bind(true))
	_show(screen)


func start_race() -> void:
	if _load_first(start_race):
		return
	_options.race_seed = int(Time.get_unix_time_from_system()) + Time.get_ticks_msec()
	var race: RaceView = RaceView.new()
	race.options = _options
	race.audio = _audio
	race.settings = _settings
	race.finished.connect(show_results)
	race.restart_requested.connect(start_race)
	race.quit_requested.connect(show_setup)
	_show(race)


func start_online() -> void:
	if _load_first(start_online):
		return
	var session: OnlineSession = OnlineSession.new()
	session.options = _options
	session.audio = _audio
	session.settings = _settings
	session.host = _address
	session.port = _port
	session.auto_connect = _auto_connect
	session.auto_ready = _auto_ready
	_auto_connect = false
	session.exit_requested.connect(show_setup)
	_show(session)


## Si hace falta, muestra la pantalla de carga y sigue con `next`. Cambiar la calidad obliga a
## compilar otra vez.
func _load_first(next: Callable) -> bool:
	var needed: Array = _settings.shader_key()
	if _prepared == needed:
		return false
	var screen: LoadingScreen = LoadingScreen.new()
	screen.audio = _audio
	screen.settings = _settings
	screen.track_id = _options.track_id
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
	get_tree().paused = false
	if _screen != null:
		_audio.stop_race_sounds()
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	add_child(screen)
