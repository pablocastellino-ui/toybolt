extends Control
## Datos para entrar a un servidor de carrera: dirección, puerto, vehículo y color.

signal connect_requested(host: String, port: int)
signal back_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var options: RaceOptions
var audio: AudioDirector
var host: String = "127.0.0.1"
var port: int = NetProtocol.DEFAULT_PORT

var _host: LineEdit
var _port: LineEdit
var _error: Label
var _swatch: ColorRect


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 700.0)
	content.add_child(UiStyle.label("En línea", 56, UiStyle.ACTION))
	content.add_child(UiStyle.label("La pista y la categoría las define el servidor.", 24,
			UiStyle.SECONDARY))
	_host = _field(content, "Dirección", host, 253)
	_port = _field(content, "Puerto", str(port), 5)
	var names: Array = RaceOptions.RaceSetup.ARCHETYPES.map(
			func(id: String) -> String: return RaceOptions.ARCHETYPE_NAMES[id])
	_selector(content, "Vehículo", names, options.archetype).changed.connect(
			func(index: int) -> void: options.archetype = index)
	var colors: Array = range(NetProtocol.COLOR_COUNT).map(func(value: int) -> String:
		return "%s, n.º %d" % [RaceOptions.COLOR_NAMES[value], value + 1])
	_selector(content, "Color", colors, options.paint).changed.connect(
			func(index: int) -> void:
				options.paint = index
				_show_color())
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(0, 16)
	content.add_child(_swatch)
	_error = UiStyle.label("", 24, UiStyle.ERROR)
	content.add_child(_error)
	var connect_button: Button = _button(content, "Conectar", _submit)
	UiStyle.primary(connect_button)
	_button(content, "Volver", back_requested.emit)
	_show_color()
	connect_button.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()


## Dirección IP o nombre de equipo.
static func is_valid_host(text: String) -> bool:
	if text.is_valid_ip_address():
		return true
	# Solo números y puntos es una IP mal escrita, no un nombre.
	var digits := RegEx.create_from_string("^[0-9.]+$")
	var name := RegEx.create_from_string(
			"^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*$")
	return text.length() <= 253 and digits.search(text) == null and name.search(text) != null


func _submit() -> void:
	var address: String = _host.text.strip_edges()
	var number: String = _port.text.strip_edges()
	if not is_valid_host(address):
		_error.text = "Dirección no válida. Ejemplo: 127.0.0.1"
		return
	if not number.is_valid_int() or number.to_int() < 1 or number.to_int() > 65535:
		_error.text = "El puerto debe ser un número entre 1 y 65535."
		return
	connect_requested.emit(address, number.to_int())


func _field(parent: Control, title: String, value: String, length: int) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var label: Label = UiStyle.label(title, 28, UiStyle.SECONDARY)
	label.custom_minimum_size.x = 180.0
	row.add_child(label)
	var field := LineEdit.new()
	field.text = value
	field.max_length = length
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_submitted.connect(func(_text: String) -> void: _submit())
	row.add_child(field)
	return field


func _selector(parent: Control, title: String, values: Array, index: int) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.index = index
	selector.changed.connect(func(_index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE))
	parent.add_child(selector)
	return selector


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 66)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button


func _show_color() -> void:
	_swatch.color = ToyPalette.COLORS[options.paint as ToyPalette.Paint]
