extends Control
## Preparación de la carrera: categoría, vehículo con sus estadísticas, bots y color.

signal race_requested
signal online_requested
signal options_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

const STAT_NAMES: Array[String] = ["Velocidad", "Aceleración", "Manejo", "Peso"]

var options: RaceOptions
var audio: AudioDirector
## Al volver de las opciones, el foco queda en su botón.
var focus_options: bool = false

var _bars: Array[ProgressBar] = []
var _values: Array[Label] = []
var _swatch: ColorRect
var _race: Button


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 700.0)
	content.add_child(UiStyle.label("TOYBOLT", 72, UiStyle.ACTION))
	content.add_child(UiStyle.label("Carrera rápida: Cocina" if options.track_id == "kitchen"
			else "Carrera rápida: pista de prueba", 30, UiStyle.SECONDARY))
	var category: Selector = _selector(content, "Categoría", ["Auto", "Avión"],
			int(options.category == VehicleState.Category.AIR))
	category.changed.connect(func(index: int) -> void:
		options.category = VehicleState.Category.AIR if index == 1 \
				else VehicleState.Category.GROUND)
	var names: Array = RaceOptions.RaceSetup.ARCHETYPES.map(
			func(id: String) -> String: return RaceOptions.ARCHETYPE_NAMES[id])
	var archetype: Selector = _selector(content, "Vehículo", names, options.archetype)
	archetype.changed.connect(func(index: int) -> void:
		options.archetype = index
		_show_stats())
	_add_stats(content)
	var counts: Array = range(1, 8).map(func(value: int) -> String: return str(value))
	_selector(content, "Bots", counts, options.bots - 1).changed.connect(
			func(index: int) -> void: options.bots = index + 1)
	var colors: Array = range(8).map(func(value: int) -> String:
		return "%s, n.º %d" % [RaceOptions.COLOR_NAMES[value], value + 1])
	_selector(content, "Color", colors, options.paint).changed.connect(
			func(index: int) -> void:
				options.paint = index
				_show_color())
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(0, 16)
	content.add_child(_swatch)
	_race = Button.new()
	_race.text = "Un jugador"
	_race.custom_minimum_size = Vector2(0, 76)
	_race.add_theme_font_size_override("font_size", 40)
	UiStyle.primary(_race)
	_race.pressed.connect(func() -> void:
		audio.play("go", AudioDirector.INTERFACE)
		race_requested.emit())
	content.add_child(_race)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	content.add_child(row)
	_secondary(row, "En línea", online_requested.emit)
	var settings: Button = _secondary(row, "Opciones", options_requested.emit)
	content.add_child(UiStyle.label(
			"Flechas o cruceta: elegir y cambiar.  Enter o A: confirmar.", 22, UiStyle.SECONDARY))
	_show_stats()
	_show_color()
	(settings if focus_options else _race).grab_focus.call_deferred()


func _secondary(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 62)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button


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
