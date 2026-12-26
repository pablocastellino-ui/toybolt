extends Node
## Flujo del juego: preparación, carrera y resultados.
## Argumentos tras "--": --autopilot --category=ground|air --track=ID --drive-test

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const DRIVE_TEST: String = "res://presentation/main_drive_test.tscn"

var _options: RaceOptions = RaceOptions.new()
var _audio: AudioDirector
var _screen: Node


func _ready() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.has("--drive-test"):
		add_child((load(DRIVE_TEST) as PackedScene).instantiate())
		return
	for argument: String in arguments:
		if argument == "--autopilot":
			_options.autopilot = true
		elif argument == "--category=air":
			_options.category = VehicleState.Category.AIR
		elif argument.begins_with("--track=") \
				and TrackRegistry.SCENES.has(argument.trim_prefix("--track=")):
			_options.track_id = argument.trim_prefix("--track=")
		elif argument != "--category=ground":
			push_warning("Argumento desconocido: %s" % argument)
	_audio = AudioDirector.new()
	add_child(_audio)
	show_setup()


func show_setup() -> void:
	var screen: SetupScreen = SetupScreen.new()
	screen.options = _options
	screen.audio = _audio
	screen.race_requested.connect(start_race)
	_show(screen)


func start_race() -> void:
	_options.race_seed = int(Time.get_unix_time_from_system()) + Time.get_ticks_msec()
	var race: RaceView = RaceView.new()
	race.options = _options
	race.audio = _audio
	race.finished.connect(show_results)
	race.restart_requested.connect(start_race)
	race.quit_requested.connect(show_setup)
	_show(race)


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
