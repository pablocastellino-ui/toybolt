extends Control
## Preparación de la carrera: categoría, vehículo con sus estadísticas, bots y color.

signal race_requested
signal online_requested
signal options_requested
signal store_requested
signal invite_accepted(entry: Dictionary)
signal group_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const AccountPanel: GDScript = preload("res://ui/account_panel.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const STAT_NAMES: Array[String] = ["Velocidad", "Aceleración", "Manejo", "Peso"]

var options: RaceOptions
var audio: AudioDirector
## Al volver de las opciones, el foco queda en su botón.
var focus_options: bool = false
## Null sin tienda: la pantalla queda como siempre.
var account: Account = null
## Al volver de la tienda, el foco queda en su botón.
var focus_store: bool = false
var focus_group: bool = false

var _bars: Array[ProgressBar] = []
var _values: Array[Label] = []
var _swatch: ColorRect
var _race: Button


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 700.0)
	content.add_child(UiStyle.label("TOYBOLT", 72, UiStyle.ACTION))
	# La de prueba solo aparece si se eligió por línea de comandos.
	var tracks: Array[String] = TrackRegistry.playable()
	if not tracks.has(options.track_id):
		tracks.append(options.track_id)
	_selector(content, "Pista", tracks.map(TrackRegistry.title),
			tracks.find(options.track_id)).changed.connect(
			func(index: int) -> void: options.track_id = tracks[index])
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
	var online: Button = _secondary(row, "En línea", online_requested.emit)
	var store: Button = null
	var group: Button = null
	if account != null and account.social != null:
		group = _secondary(row, "Grupo", group_requested.emit)
		var show_group: Callable = func() -> void: group.visible = account.is_online()
		account.changed.connect(show_group)
		show_group.call()
	if account != null:
		store = _secondary(row, "Tienda", store_requested.emit)
	var settings: Button = _secondary(row, "Opciones", options_requested.emit)
	content.add_child(UiStyle.label(
			"Flechas o cruceta: elegir y cambiar.  Enter o A: confirmar.", 22, UiStyle.SECONDARY))
	_show_stats()
	_show_color()
	if account != null:
		_add_account([_race, online, store, settings], settings)
	var first: Button = settings if focus_options else _race
	if focus_group and group != null and group.visible:
		first = group
	UiStyle.focus_later(store if focus_store and store != null else first)


# Panel a la derecha; se llega con "derecha" desde el botón principal y el último de la fila.
func _add_account(buttons: Array, last: Button) -> void:
	var panel: AccountPanel = AccountPanel.new()
	panel.account = account
	panel.audio = audio
	panel.home = _race
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -480.0
	panel.offset_right = -40.0
	panel.offset_top = 48.0
	panel.invite_accepted.connect(invite_accepted.emit)
	var link: Callable = func() -> void:
		var target: Button = panel.first_button()
		for button: Button in [buttons[0], last]:
			button.focus_neighbor_right = NodePath() if target == null \
					else button.get_path_to(target)
	panel.focus_changed.connect(link)
	add_child(panel)
	link.call()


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
