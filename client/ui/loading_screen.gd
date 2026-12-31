extends CanvasLayer
## Prepara la tarjeta de video antes de la primera carrera: dibuja una detrás del cartel, para
## que los sombreadores no se compilen con la carrera en marcha. En línea esa pausa haría que
## el servidor diera por perdido al jugador.

signal finished

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

## Fotogramas para que el cartel se vea antes de cargar.
const DRAW_FRAMES: int = 3
## Termina tras estos fotogramas fluidos seguidos.
const SMOOTH_FRAMES: int = 20
const SMOOTH_USEC: int = 50000
## Un equipo lento quizá nunca sea fluido.
const MAX_FRAMES: int = 150

var audio: AudioDirector
var settings: GraphicsSettings
var track_id: String

var _race: RaceView
var _frames: int = 0
var _smooth: int = 0
var _previous_usec: int = 0


func _ready() -> void:
	# Por encima de la interfaz de la carrera.
	layer = 50
	var root := Control.new()
	add_child(root)
	var content: VBoxContainer = UiStyle.package_screen(root, 800.0)
	content.add_child(UiStyle.label("Preparando la batalla" if TrackRegistry.is_arena(track_id)
			else "Preparando la carrera", 48, UiStyle.ACTION))
	content.add_child(UiStyle.label(TrackRegistry.title(track_id), 32, UiStyle.SECONDARY))
	var text: Label = UiStyle.label(
			"La primera vez en cada equipo puede tardar un poco más.", 28)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 720.0
	content.add_child(text)
	AudioServer.set_bus_mute(0, true)


func _exit_tree() -> void:
	audio.stop_all()
	AudioServer.set_bus_mute(0, false)


func _process(_delta: float) -> void:
	_frames += 1
	if _race == null:
		if _frames > DRAW_FRAMES:
			_start_race()
		return
	var now: int = Time.get_ticks_usec()
	_smooth = _smooth + 1 if now - _previous_usec < SMOOTH_USEC else 0
	_previous_usec = now
	if _smooth >= SMOOTH_FRAMES or _frames >= MAX_FRAMES:
		set_process(false)
		finished.emit()


func _start_race() -> void:
	var options: RaceOptions = RaceOptions.new()
	options.choose_track(track_id)
	options.autopilot = true
	_race = RaceView.new()
	_race.options = options
	_race.audio = audio
	_race.settings = settings
	add_child(_race)
	# Escape no debe abrir la pausa de una carrera que no se ve.
	_race.set_process_unhandled_input(false)
	_previous_usec = Time.get_ticks_usec()
