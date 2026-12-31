extends Control
## Preparación de un jugador: modo, pista o arena, vehículo con sus estadísticas, bots y color.

signal race_requested
signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const STAT_NAMES: Array[String] = ["Velocidad", "Aceleración", "Manejo", "Peso"]

var options: RaceOptions
var audio: AudioDirector
var _bars: Array[ProgressBar] = []
var _values: Array[Label] = []
var _swatch: ColorRect
var _race: Button
var _track: Selector
var _tracks: Array[String] = []


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 700.0)
	# Con el selector de modo, así queda margen arriba y abajo.
	content.add_theme_constant_override("separation", 12)
	content.add_child(UiStyle.label("Un jugador", 56, UiStyle.ACTION))
	# El orden es el de RaceConfig.Mode.
	_selector(content, "Modo", ["Carrera", "Batalla"], options.mode).changed.connect(
			func(index: int) -> void:
				options.set_mode(index as RaceConfig.Mode)
				_show_mode())
	_track = _selector(content, "Pista", [""], 0)
	_track.changed.connect(func(index: int) -> void: options.track_id = _tracks[index])
	# El orden es el de VehicleState.Category.
	var category: Selector = _selector(content, "Categoría", ["Auto", "Avión", "Nave"],
			options.category)
	var archetype: Selector = _selector(content, "Vehículo",
			VehicleModels.labels(options.category), options.archetype)
	category.changed.connect(func(index: int) -> void:
		options.category = index as VehicleState.Category
		archetype.options = PackedStringArray(VehicleModels.labels(options.category))
		archetype.show_index(options.archetype))
	archetype.changed.connect(func(index: int) -> void:
		options.archetype = index
		_show_stats())
	_add_stats(content)
	var counts: Array = range(1, RaceConfig.MAX_PARTICIPANTS).map(func(value: int) -> String: return str(value))
	_selector(content, "Bots", counts, options.bots - 1).changed.connect(
			func(index: int) -> void: options.bots = index + 1)
	var colors: Array = range(RaceOptions.COLOR_NAMES.size()).map(func(value: int) -> String:
		return "%s, n.º %d" % [RaceOptions.COLOR_NAMES[value], value + 1])
	_selector(content, "Color", colors, options.paint).changed.connect(
			func(index: int) -> void:
				options.paint = index
				_show_color())
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(0, 16)
	content.add_child(_swatch)
	_race = Button.new()
	_race.custom_minimum_size = Vector2(0, 76)
	_race.add_theme_font_size_override("font_size", 40)
	UiStyle.primary(_race)
	_race.pressed.connect(func() -> void:
		audio.play("go", AudioDirector.INTERFACE)
		race_requested.emit())
	content.add_child(_race)
	var back := Button.new()
	back.text = "Volver"
	back.custom_minimum_size = Vector2(0, 62)
	back.pressed.connect(_close)
	content.add_child(back)
	content.add_child(UiStyle.label(
			"Flechas o cruceta: elegir y cambiar.  Enter o A: confirmar.", 22, UiStyle.SECONDARY))
	_show_stats()
	_show_color()
	_show_mode()
	UiStyle.focus_later(_race)


## La lista de pistas y el botón siguen al modo.
func _show_mode() -> void:
	_tracks = TrackRegistry.arenas() if options.is_battle() else TrackRegistry.playable()
	# La de prueba solo aparece si se eligió por línea de comandos.
	if not _tracks.has(options.track_id):
		_tracks.append(options.track_id)
	_track.title = "Arena" if options.is_battle() else "Pista"
	_track.options = PackedStringArray(_tracks.map(TrackRegistry.title))
	_track.show_index(_tracks.find(options.track_id))
	_race.text = "Batallar" if options.is_battle() else "Correr"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	audio.play("click", AudioDirector.INTERFACE)
	closed.emit()


func _selector(parent: Control, title: String, values: Array, index: int) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.index = index
	selector.changed.connect(func(_index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE))
	selector.focus_entered.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE))
	parent.add_child(selector)
	return selector


func _add_stats(parent: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	parent.add_child(grid)
	for stat: String in STAT_NAMES:
		grid.add_child(UiStyle.label(stat, 24, UiStyle.SECONDARY))
		var bar := ProgressBar.new()
		bar.max_value = VehicleStats.MAX_VALUE
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(380, 20)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background", UiStyle.box(UiStyle.INK.lightened(0.18)))
		bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.CREAM))
		grid.add_child(bar)
		_bars.append(bar)
		var value: Label = UiStyle.label("", 24)
		grid.add_child(value)
		_values.append(value)


func _show_stats() -> void:
	var stats: VehicleStats = RaceOptions.RaceSetup.archetype(
			RaceOptions.RaceSetup.ARCHETYPES[options.archetype])
	var values: Array[int] = [stats.speed, stats.acceleration, stats.handling, stats.weight]
	for index: int in values.size():
		_bars[index].value = values[index]
		_values[index].text = "%d / 10" % values[index]


func _show_color() -> void:
	_swatch.color = ToyPalette.COLORS[options.paint as ToyPalette.Paint]
