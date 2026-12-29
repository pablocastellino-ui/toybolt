extends Control
## Menú principal "El blíster" (especificación funcional 12.1): la lista sobre el cartón, en el
## color del vehículo, y el vehículo en su burbuja de plástico. El garaje se abre en el lugar.
## Las medidas son las de la maqueta a 1920x1080; en otras proporciones el diseño se centra.

signal race_setup_requested
signal online_requested
## `from` es la entrada usada ("private" o "friends"), para devolverle el foco.
signal group_requested(from: String)
signal store_requested
signal options_requested
signal invite_accepted(entry: Dictionary)

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const AccountPanel: GDScript = preload("res://ui/account_panel.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const VehiclePreview: GDScript = preload("res://presentation/vehicle_preview.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const SocialData: GDScript = preload("res://platform/social_data.gd")

const DESIGN: Vector2 = Vector2(1920.0, 1080.0)
const CARTON_CONTRAST: float = 5.0
## Oscurecido inicial del cartón: el rojo de la maqueta.
const CARTON_SHADE: float = 0.17
const DIM_CONTRAST: float = 3.2
const TAG_CONTRAST: float = 4.5
const HINT: String = "Flechas o cruceta: elegir"
const CONFIRM: String = "Enter o A: confirmar"
## En el garaje, confirmar pasa a la opción siguiente.
const GARAGE_CONFIRM: String = "Enter o A: cambiar"
const SOON: String = "Próximamente"
const OFFLINE: String = "Sin conexión"
const BLISTER: Rect2 = Rect2(850, 130, 990, 610)
const PREVIEW: Rect2 = Rect2(903, 171, 884, 529)
const MODES: Array[Array] = [["solo", "Un jugador"], ["online", "En línea"],
		["private", "Privada"]]
const ENTRIES: Array[Array] = [["garage", "Garaje"], ["pass", "Pase y desafíos"],
		["store", "Tienda"], ["friends", "Amigos y grupo"], ["profile", "Perfil y récords"],
		["options", "Opciones"]]
const DESCRIPTIONS: Dictionary[String, String] = {
	"solo": "Contra 1 a 15 bots. Funciona sin conexión.",
	"online": "Hasta 16 vehículos, contra otros jugadores.",
	"private": "Una sala con tus reglas para tu grupo.",
	"garage": "Elige tu vehículo y su color.",
	"store": "Cosméticos. Nada de aquí da ventaja en carrera.",
	"friends": "Invita, únete o cambia el líder del grupo.",
	"options": "Calidad de imagen y destellos.",
}
const CATEGORY_NAMES: Array[String] = ["Auto", "Avión", "Nave"]
## Arquetipo según el género de la categoría.
const ARCHETYPE_MALE: Array[String] = ["equilibrado", "ligero", "ágil", "pesado"]
const ARCHETYPE_FEMALE: Array[String] = ["equilibrada", "ligera", "ágil", "pesada"]
## Nombre, columna y fila de cada estadística.
const STATS: Array[Array] = [["Velocidad", 0, 0], ["Manejo", 1, 0], ["Aceleración", 0, 1],
		["Peso", 1, 1]]
## Comienzo del nombre, comienzo de la barra y fin del valor de cada columna.
const STAT_COLUMNS: Array[Vector3] = [Vector3(1237, 1378, 1548), Vector3(1580, 1670, 1840)]
const BAR_SIZE: Vector2 = Vector2(130, 16)

var options: RaceOptions
var audio: AudioDirector
## Null sin tienda.
var account: Account = null
## Entrada con el foco al abrir: "solo", "online", "private", "garage", "store", "friends"
## u "options".
var focus_entry: String = "solo"

## Botones de la lista y de los modos, por identificador.
var buttons: Dictionary[String, Button] = {}
## Aviso junto a cada entrada desactivada.
var tags: Dictionary[String, Label] = {}
## Categoría, vehículo y color; solo visibles en el garaje.
var selectors: Array[Selector] = []
var back_button: Button

var _carton: Color
var _stage: Control
var _background: Control
var _list: Control
var _garage: Control
var _play_block: Panel
var _play_label: Label
var _description: Label
var _confirm: Label
var _name: Label
var _kind: Label
var _values: Array[Label] = []
var _fills: Array[Panel] = []
var _footer: Control
var _preview: VehiclePreview
var _panel: AccountPanel = null
var _regular: Font
var _last_mode: String = "solo"


static func contrast(first: Color, second: Color) -> float:
	var a: float = first.srgb_to_linear().get_luminance()
	var b: float = second.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


## La pintura oscurecida, sin cambiar el tono, hasta que el texto crema se lea.
static func carton_color(paint: Color) -> Color:
	var shade: float = CARTON_SHADE
	var result: Color = paint.darkened(shade)
	while contrast(result, UiStyle.CREAM) < CARTON_CONTRAST:
		shade += 0.01
		result = paint.darkened(shade)
	return result


## El cartón aclarado hacia el crema hasta llegar al contraste pedido.
static func faded(carton: Color, ratio: float) -> Color:
	var weight: float = 0.0
	while weight < 1.0 and contrast(carton.lerp(UiStyle.CREAM, weight), carton) < ratio:
		weight += 0.02
	return carton.lerp(UiStyle.CREAM, weight)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.menu_theme()
	_regular = theme.default_font
	_carton = carton_color(_paint())
	_background = _canvas(self, _draw_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.size = DESIGN
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	resized.connect(_center)
	_center()
	_build_blister()
	_build_title_and_list()
	_build_garage()
	_build_vehicle_card()
	_footer = _group_node(_stage)
	_description = _text(_stage, "", 32, UiStyle.CREAM, Vector2(80, 880))
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_constant_override("line_spacing", 0)
	_description.size = Vector2(500, 80)
	var hint: Label = _text(_stage, HINT, 28, UiStyle.CREAM, Vector2.ZERO)
	_put(hint, 80, 1032)
	var confirm: Label = _text(_stage, CONFIRM, 28, UiStyle.CREAM, Vector2.ZERO)
	_put(confirm, 80 + _width(HINT, 28) + 32, 1032)
	_confirm = confirm
	if account != null:
		_add_account()
		account.changed.connect(_on_account_changed)
		if account.social != null:
			account.social.group_changed.connect(_show_footer)
	_show_vehicle()
	_show_availability()
	var first: Button = buttons.get(focus_entry, buttons["solo"])
	UiStyle.focus_later(buttons["solo"] if first.disabled else first)


func _unhandled_input(event: InputEvent) -> void:
	if _garage.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_garage()


func open_garage() -> void:
	_list.hide()
	_garage.show()
	_description.text = DESCRIPTIONS["garage"]
	_confirm.text = GARAGE_CONFIRM
	if _panel != null:
		_panel.set_home(selectors[0])
	UiStyle.focus_later(selectors[0])


func close_garage() -> void:
	audio.play("click", AudioDirector.INTERFACE)
	_garage.hide()
	_list.show()
	_confirm.text = CONFIRM
	UiStyle.focus_later(buttons["garage"])


func _paint() -> Color:
	return ToyPalette.COLORS[options.paint as ToyPalette.Paint]


func _center() -> void:
	_stage.position = ((size - DESIGN) * 0.5).floor()
	_background.queue_redraw()


# --- Construcción ---

func _canvas(parent: Control, drawing: Callable) -> Control:
	var canvas := Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(drawing.bind(canvas))
	parent.add_child(canvas)
	return canvas


func _group_node(parent: Control) -> Control:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


func _text(parent: Control, text: String, size_px: int, color: Color, at: Vector2,
		font: Font = null) -> Label:
	var label: Label = UiStyle.label(text, size_px, color)
	if font != null:
		label.add_theme_font_override("font", font)
	label.position = at
	parent.add_child(label)
	return label


# Centra el texto en una altura, como las cajas de la maqueta.
func _put(label: Label, x: float, center_y: float) -> void:
	var font: Font = label.get_theme_font("font") if label.has_theme_font_override("font") \
			else _regular
	var height: float = font.get_height(label.get_theme_font_size("font_size"))
	label.position = Vector2(x, roundf(center_y - height * 0.5))


func _width(text: String, size_px: int, font: Font = null) -> float:
	var used: Font = _regular if font == null else font
	return ceilf(used.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)


func _build_blister() -> void:
	_canvas(_stage, _draw_blister)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(UiStyle.INK, 0.5), Color(UiStyle.INK, 0.38),
			Color(UiStyle.INK, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var shadow := TextureRect.new()
	shadow.texture = texture
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.position = Vector2(920, 616)
	shadow.size = Vector2(866, 106)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(shadow)
	_preview = VehiclePreview.new()
	_preview.size = Vector2i(PREVIEW.size)
	add_child(_preview)
	var picture := TextureRect.new()
	picture.texture = _preview.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.position = PREVIEW.position
	picture.size = PREVIEW.size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# El visor transparente entrega el color ya multiplicado: así no queda un halo oscuro.
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	picture.material = blend
	_stage.add_child(picture)
	# Se dibuja a la resolución de la ventana, no a la del diseño.
	var fit: Callable = func() -> void:
		var scale_now: float = maxf(get_viewport().get_final_transform().get_scale().x, 0.25)
		_preview.size = Vector2i((PREVIEW.size * scale_now).round())
	get_viewport().size_changed.connect(fit)
	fit.call()
	_canvas(_stage, _draw_shine)


func _build_title_and_list() -> void:
	var title: Label = _text(_stage, "TOYBOLT", 116, UiStyle.CREAM, Vector2.ZERO,
			UiStyle.TITLE_FONT)
	_put(title, 80, 114)
	_list = _group_node(_stage)
	_play_block = Panel.new()
	_play_block.position = Vector2(52, 212)
	_play_block.size = Vector2(_width("Jugar", 104, UiStyle.BOLD_FONT) + 64, 122)
	_play_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(_play_block)
	_play_label = _text(_list, "Jugar", 104, UiStyle.CREAM, Vector2.ZERO, UiStyle.BOLD_FONT)
	_put(_play_label, 80, 270)
	_paint_play(false)
	var x: float = 80.0
	for mode: Array in MODES:
		var button: Button = _entry(mode[0], mode[1], 32)
		button.position = Vector2(x, 350)
		button.size = Vector2(_width(mode[1], 32) + 50, 60)
		x += button.size.x + 12.0
	_tag("private", x + 4.0, 380)
	var y: float = 434.0
	for entry: Array in ENTRIES:
		var button: Button = _entry(entry[0], entry[1], 48)
		button.position = Vector2(56, y)
		button.size = Vector2(_width(entry[1], 48) + 48, 66)
		_tag(entry[0], button.position.x + button.size.x + 8.0, y + 33.0)
		y += 72.0
	buttons["solo"].pressed.connect(func() -> void: race_setup_requested.emit())
	buttons["online"].pressed.connect(func() -> void: online_requested.emit())
	buttons["private"].pressed.connect(func() -> void: group_requested.emit("private"))
	buttons["garage"].pressed.connect(open_garage)
	buttons["store"].pressed.connect(func() -> void: store_requested.emit())
	buttons["friends"].pressed.connect(func() -> void: group_requested.emit("friends"))
	buttons["options"].pressed.connect(func() -> void: options_requested.emit())


func _entry(id: String, text: String, size_px: int) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", size_px)
	var empty := StyleBoxEmpty.new()
	button.add_theme_stylebox_override("focus", empty)
	_paint_entry(button, id, false)
	button.pressed.connect(func() -> void: audio.play("click", AudioDirector.INTERFACE))
	button.focus_entered.connect(_on_entry_focus.bind(id))
	button.focus_exited.connect(func() -> void:
		_paint_entry(button, id, false)
		_paint_play(false))
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.grab_focus())
	_list.add_child(button)
	buttons[id] = button
	return button


func _tag(id: String, x: float, center_y: float) -> void:
	var tag: Label = _text(_list, SOON, 22, UiStyle.CREAM, Vector2.ZERO)
	_put(tag, x, center_y)
	tag.hide()
	tags[id] = tag


func _is_mode(id: String) -> bool:
	return MODES.any(func(mode: Array) -> bool: return mode[0] == id)


# El foco es la selección: relleno amarillo y texto tinta, sin marco.
func _paint_entry(button: Button, id: String, selected: bool) -> void:
	var dim: Color = faded(_carton, DIM_CONTRAST)
	var text: Color = UiStyle.INK if selected else UiStyle.CREAM
	var fill: Color = UiStyle.ACTION if selected else Color.TRANSPARENT
	var style: StyleBoxFlat
	if _is_mode(id):
		style = UiStyle.box(fill, dim if button.disabled else UiStyle.CREAM, 3)
	else:
		style = UiStyle.box(fill)
	style.draw_center = selected
	style.set_content_margin_all(0)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, style)
	for name: String in ["font_color", "font_hover_color", "font_focus_color",
			"font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(name, text)
	button.add_theme_color_override("font_disabled_color", dim)


func _paint_play(selected: bool) -> void:
	var style: StyleBoxFlat = UiStyle.box(UiStyle.ACTION if selected else Color.TRANSPARENT)
	_play_block.add_theme_stylebox_override("panel", style)
	_play_label.add_theme_color_override("font_color",
			UiStyle.INK if selected else UiStyle.CREAM)


func _on_entry_focus(id: String) -> void:
	_paint_entry(buttons[id], id, true)
	_paint_play(_is_mode(id))
	_description.text = DESCRIPTIONS.get(id, "")
	if _is_mode(id):
		_last_mode = id
	if _panel != null:
		_panel.set_home(buttons[id])


# Entradas sin función: visibles, atenuadas, sin foco y con su aviso.
func _show_availability() -> void:
	var social: Social = null if account == null else account.social
	var why: Dictionary[String, String] = {"pass": SOON, "profile": SOON}
	if account == null:
		why["store"] = SOON
	if social == null:
		why["friends"] = SOON
		why["private"] = SOON
	elif not account.is_online():
		why["friends"] = OFFLINE
		why["private"] = OFFLINE
	var focused: Control = get_viewport().gui_get_focus_owner()
	for id: String in buttons:
		var button: Button = buttons[id]
		button.disabled = why.has(id)
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		_paint_entry(button, id, button == focused and not button.disabled)
		if tags.has(id):
			tags[id].visible = button.disabled
			tags[id].text = why.get(id, SOON)
			tags[id].add_theme_color_override("font_color", faded(_carton, TAG_CONTRAST))
	if focused != null and focused in buttons.values() and (focused as Button).disabled:
		UiStyle.focus_later(buttons["solo"])
	if _last_mode == "private" and buttons["private"].disabled:
		_last_mode = "solo"
	_link_focus()


func _on_account_changed() -> void:
	# Retirada, sigue suscrita hasta el final del fotograma.
	if not is_inside_tree():
		return
	_show_availability()
	_show_footer()


func _link_focus() -> void:
	var modes: Array[Button] = []
	for mode: Array in MODES:
		if not buttons[mode[0]].disabled:
			modes.append(buttons[mode[0]])
	var list: Array[Button] = []
	for entry: Array in ENTRIES:
		if not buttons[entry[0]].disabled:
			list.append(buttons[entry[0]])
	var target: Button = null if _panel == null else _panel.first_button()
	var last: Button = buttons[_last_mode]
	for index: int in modes.size():
		var button: Button = modes[index]
		_neighbors(button,
				button, list[0],
				modes[maxi(index - 1, 0)], modes[mini(index + 1, modes.size() - 1)])
		# "Derecha" desde el último modo activo lleva al panel.
		if target != null and index == modes.size() - 1:
			button.focus_neighbor_right = button.get_path_to(target)
	for index: int in list.size():
		var button: Button = list[index]
		_neighbors(button,
				last if index == 0 else list[index - 1],
				list[mini(index + 1, list.size() - 1)],
				button, button if target == null else target)


func _neighbors(button: Button, up: Button, down: Button, left: Button, right: Button) -> void:
	button.focus_neighbor_top = button.get_path_to(up)
	button.focus_neighbor_bottom = button.get_path_to(down)
	button.focus_neighbor_left = button.get_path_to(left)
	button.focus_neighbor_right = button.get_path_to(right)


func _build_garage() -> void:
	_garage = _group_node(_stage)
	_garage.hide()
	var title: Label = _text(_garage, "Garaje", 104, UiStyle.CREAM, Vector2.ZERO,
			UiStyle.BOLD_FONT)
	_put(title, 80, 270)
	# El orden de las categorías es el de VehicleState.Category.
	var category: Selector = _selector("Categoría", CATEGORY_NAMES, options.category, 370)
	var archetype: Selector = _selector("Vehículo", VehicleModels.labels(options.category),
			options.archetype, 446)
	var colors: Array = range(RaceOptions.COLOR_NAMES.size()).map(func(value: int) -> String:
		return "%s, n.º %d" % [RaceOptions.COLOR_NAMES[value], value + 1])
	var color: Selector = _selector("Color", colors, options.paint, 522)
	category.changed.connect(func(index: int) -> void:
		options.category = index as VehicleState.Category
		archetype.options = PackedStringArray(VehicleModels.labels(options.category))
		archetype.show_index(options.archetype)
		_show_vehicle())
	archetype.changed.connect(func(index: int) -> void:
		options.archetype = index
		_show_vehicle())
	color.changed.connect(func(index: int) -> void:
		options.paint = index
		_show_vehicle())
	back_button = Button.new()
	back_button.text = "Volver"
	back_button.position = Vector2(80, 622)
	back_button.size = Vector2(200, 66)
	_garage.add_child(back_button)
	_select_style(back_button)
	back_button.pressed.connect(close_garage)
	var chain: Array[Button] = [category, archetype, color, back_button]
	for index: int in chain.size():
		var button: Button = chain[index]
		_neighbors(button, chain[maxi(index - 1, 0)], chain[mini(index + 1, chain.size() - 1)],
				button, button)


func _selector(title: String, values: Array, index: int, y: float) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.index = index
	selector.changed.connect(func(_index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE))
	_garage.add_child(selector)
	selector.custom_minimum_size = Vector2(540, 64)
	selector.position = Vector2(80, y)
	selector.size = selector.custom_minimum_size
	_select_style(selector)
	selectors.append(selector)
	return selector


func _select_style(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 32)
	var normal: StyleBoxFlat = UiStyle.box(Color.TRANSPARENT, UiStyle.CREAM, 3)
	normal.draw_center = false
	var selected: StyleBoxFlat = UiStyle.box(UiStyle.ACTION, UiStyle.CREAM, 3)
	var empty := StyleBoxEmpty.new()
	button.add_theme_stylebox_override("focus", empty)
	var apply: Callable = func(focused: bool) -> void:
		for state: String in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, selected if focused else normal)
		for name: String in ["font_color", "font_hover_color", "font_focus_color",
				"font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(name, UiStyle.INK if focused else UiStyle.CREAM)
	apply.call(false)
	button.focus_entered.connect(apply.bind(true))
	button.focus_exited.connect(apply.bind(false))
	button.mouse_entered.connect(button.grab_focus)


func _build_vehicle_card() -> void:
	_name = _text(_stage, "", 76, UiStyle.INK, Vector2.ZERO, UiStyle.BOLD_FONT)
	_put(_name, 850, 820)
	_kind = _text(_stage, "", 32, UiStyle.INK, Vector2.ZERO)
	_put(_kind, 850, 885)
	for stat: Array in STATS:
		var column: Vector3 = STAT_COLUMNS[stat[1]]
		var center_y: float = 802.0 + 44.0 * int(stat[2])
		var title: Label = _text(_stage, stat[0], 30, UiStyle.INK, Vector2.ZERO)
		_put(title, column.x, center_y)
		var track: Panel = _bar(Color("#C9BFA9"), Vector2(column.y, center_y - 8.0))
		track.size = BAR_SIZE
		_fills.append(_bar(UiStyle.INK, track.position))
		var value: Label = _text(_stage, "", 30, UiStyle.INK, Vector2.ZERO, UiStyle.BOLD_FONT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size.x = 40.0
		_put(value, column.z - 40.0, center_y)
		_values.append(value)


func _bar(color: Color, at: Vector2) -> Panel:
	var bar := Panel.new()
	var style: StyleBoxFlat = UiStyle.box(color)
	style.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("panel", style)
	bar.position = at
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(bar)
	return bar


# Panel arriba a la derecha, solo cuando pide atención.
func _add_account() -> void:
	_panel = AccountPanel.new()
	_panel.account = account
	_panel.audio = audio
	_panel.home = buttons["solo"]
	_panel.position = Vector2(1440, 48)
	_panel.custom_minimum_size.x = 440
	_panel.invite_accepted.connect(invite_accepted.emit)
	_panel.focus_changed.connect(_link_focus)
	_stage.add_child(_panel)


# --- Lo que cambia ---

func _show_vehicle() -> void:
	_carton = carton_color(_paint())
	_background.queue_redraw()
	_preview.show_vehicle(options.category, options.archetype, options.paint)
	_name.text = VehicleModels.vehicle_name(options.category, options.archetype)
	var adjectives: Array[String] = ARCHETYPE_FEMALE \
			if options.category == VehicleState.Category.SPACE else ARCHETYPE_MALE
	_kind.text = "%s %s, n.º %d" % [CATEGORY_NAMES[options.category],
			adjectives[options.archetype], options.paint + 1]
	var stats: VehicleStats = RaceOptions.RaceSetup.archetype(
			RaceOptions.RaceSetup.ARCHETYPES[options.archetype])
	var values: Dictionary[String, int] = {"Velocidad": stats.speed, "Manejo": stats.handling,
			"Aceleración": stats.acceleration, "Peso": stats.weight}
	for index: int in STATS.size():
		var value: int = values[STATS[index][0]]
		_values[index].text = str(value)
		_fills[index].size = Vector2(BAR_SIZE.x * value / VehicleStats.MAX_VALUE, BAR_SIZE.y)
	for id: String in buttons:
		_paint_entry(buttons[id], id, buttons[id].has_focus())
	for id: String in tags:
		tags[id].add_theme_color_override("font_color", faded(_carton, TAG_CONTRAST))
	_show_footer()


# Grupo e integrantes; sin grupo, el nombre y el estado de la cuenta.
func _show_footer() -> void:
	for child: Node in _footer.get_children():
		_footer.remove_child(child)
		child.queue_free()
	if account == null:
		return
	var social: Social = account.social
	if social == null or not social.in_group():
		var name: String = account.display_name()
		var line: String = "%s: %s" % [name if not name.is_empty() else "Cuenta",
				AccountPanel.STATE_NAMES[account.state]]
		var label: Label = _text(_footer, line, 28, UiStyle.INK, Vector2.ZERO)
		_put(label, 1840.0 - _width(line, 28), 1032)
		return
	var members: Array = social.group["members"]
	var title: String = "Grupo %d de %d" % [members.size(), SocialData.MAX_MEMBERS]
	# Con muchos integrantes van en dos filas.
	var rows: int = 1 if members.size() <= 4 else 2
	var columns: int = ceili(members.size() / float(rows))
	var font_size: int = 28 if rows == 1 else 24
	var height: float = 44.0 if rows == 1 else 36.0
	var widest: float = (1840.0 - 680.0 - _width(title, 28) - 14.0 * columns) / columns
	var chips: Array[Label] = []
	var widths: Array[float] = []
	widths.resize(columns)
	widths.fill(0.0)
	for index: int in members.size():
		var member: Dictionary = members[index]
		# La marca va delante para que no la corte un nombre largo.
		var text: String = ("Líder: " if member["playerId"] == social.group["leaderId"] else "") \
				+ str(member["displayName"])
		var chip := Label.new()
		chip.text = text
		chip.add_theme_font_size_override("font_size", font_size)
		chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var style: StyleBoxFlat = UiStyle.box(UiStyle.INK)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(0)
		chip.add_theme_stylebox_override("normal", style)
		_footer.add_child(chip)
		chips.append(chip)
		var column: int = index % columns
		widths[column] = maxf(widths[column], minf(_width(text, font_size) + 28.0, widest))
	var x: float = 1840.0 + 14.0
	for width: float in widths:
		x -= width + 14.0
	var label: Label = _text(_footer, title, 28, UiStyle.INK, Vector2.ZERO)
	_put(label, x - 14.0 - _width(title, 28), 1032)
	for index: int in chips.size():
		var column: int = index % columns
		var left: float = x
		for before: int in column:
			left += widths[before] + 14.0
		var top: float = 1010.0 if rows == 1 else 995.0 + 42.0 * (index / columns)
		chips[index].position = Vector2(left, top)
		chips[index].size = Vector2(widths[column], height)


# --- Dibujo ---

# Cartón, corte diagonal con doble franja, troquel para colgar y línea punteada.
func _draw_background(canvas: Control) -> void:
	var origin: Vector2 = _stage.position
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), _carton)
	var top: float = -origin.y
	var bottom: float = canvas.size.y - origin.y
	# Borde diagonal en `x0` a la altura 0, prolongado hasta los bordes de la ventana.
	var edge: Callable = func(x0: float, y: float) -> Vector2:
		return origin + Vector2(x0 - y / 3.0, y)
	var right: float = maxf(canvas.size.x, origin.x + 1500.0)
	var cream: PackedVector2Array = [edge.call(980.0, top), Vector2(right, 0.0),
			Vector2(right, canvas.size.y), edge.call(980.0, bottom)]
	var stripe: PackedVector2Array = [edge.call(930.0, top), edge.call(955.0, top),
			edge.call(955.0, bottom), edge.call(930.0, bottom)]
	canvas.draw_colored_polygon(cream, UiStyle.CREAM)
	canvas.draw_colored_polygon(stripe, UiStyle.CREAM)
	for x0: float in [930.0, 955.0, 980.0]:
		canvas.draw_line(edge.call(x0, top), edge.call(x0, bottom), UiStyle.CREAM, 1.0, true)
	var slot: StyleBoxFlat = UiStyle.box(UiStyle.INK)
	slot.set_corner_radius_all(16)
	canvas.draw_style_box(slot, Rect2(origin + Vector2(1205, 44), Vector2(280, 32)))
	canvas.draw_circle(origin + Vector2(1345, 56), 30.0, UiStyle.INK, true, -1.0, true)
	var x: float = 0.0
	while x < canvas.size.x:
		canvas.draw_rect(Rect2(x, origin.y + 982.0, 18.0, 4.0), UiStyle.INK)
		x += 32.0


func _draw_blister(canvas: Control) -> void:
	# El núcleo de la sombra queda tapado por el interior: afuera solo se ve el difuminado.
	var shadow: StyleBoxFlat = _bubble(Color(UiStyle.INK, 0.3), 0)
	shadow.shadow_color = shadow.bg_color
	shadow.shadow_size = 60
	shadow.shadow_offset = Vector2(0, 26)
	canvas.draw_style_box(shadow, BLISTER.grow(-30))
	var ring: StyleBoxFlat = _bubble(Color.TRANSPARENT, 16)
	ring.draw_center = false
	ring.border_color = Color(1, 1, 1, 0.55)
	ring.set_border_width_all(16)
	canvas.draw_style_box(ring, BLISTER.grow(16))
	var line: StyleBoxFlat = _bubble(Color.TRANSPARENT, 18)
	line.draw_center = false
	line.border_color = Color(UiStyle.INK, 0.28)
	line.set_border_width_all(2)
	canvas.draw_style_box(line, BLISTER.grow(18))
	var inside: StyleBoxFlat = _bubble(Color("#DCD3C0"), 0)
	inside.border_color = Color.WHITE
	inside.set_border_width_all(3)
	canvas.draw_style_box(inside, BLISTER)


func _bubble(fill: Color, grow: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.corner_radius_top_left = 70 + grow
	style.corner_radius_top_right = 70 + grow
	style.corner_radius_bottom_left = 40 + grow
	style.corner_radius_bottom_right = 40 + grow
	style.corner_detail = 16
	return style


# Los dos brillos del plástico, por delante del vehículo.
func _draw_shine(canvas: Control) -> void:
	var at: Callable = func(x: float, y: float) -> Vector2:
		return BLISTER.position + Vector2(3, 3) + Vector2(x, y) * (984.0 / 990.0)
	var flash := PackedVector2Array([at.call(70, 26), at.call(700, 26), at.call(560, 58)])
	_curve(flash, at.call(110, 58), at.call(58, 62), at.call(52, 120))
	flash.append(at.call(36, 300))
	flash.append(at.call(36, 90))
	_curve(flash, at.call(36, 90), at.call(36, 34), at.call(70, 26))
	flash.remove_at(flash.size() - 1)
	canvas.draw_colored_polygon(flash, Color(1, 1, 1, 0.6))
	var stroke := PackedVector2Array([at.call(948, 150), at.call(948, 500)])
	_curve(stroke, at.call(948, 500), at.call(944, 566), at.call(880, 574))
	for outline: PackedVector2Array in Geometry2D.offset_polyline(stroke, 4.5,
			Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		canvas.draw_colored_polygon(outline, Color(1, 1, 1, 0.75))


# Agrega una curva cuadrática desde `from`.
static func _curve(points: PackedVector2Array, from: Vector2, control: Vector2,
		to: Vector2) -> void:
	for step: int in range(1, 13):
		var t: float = step / 12.0
		points.append(from.lerp(control, t).lerp(control.lerp(to, t), t))
