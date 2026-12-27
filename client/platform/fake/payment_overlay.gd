extends CanvasLayer
## Superposición de pago de la tienda de prueba. Atrapa el foco y lo devuelve al cerrar.

signal decided(authorized: bool)

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

var product: String = ""
var price: String = ""

var _buttons: Array[Button] = []
var _previous: Control = null
var _last: Control = null
var _done: bool = false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous = get_viewport().gui_get_focus_owner()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	# El velo tapa el ratón para lo que haya debajo.
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.INK, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 760.0
	var style: StyleBoxFlat = UiStyle.box(UiStyle.INK, UiStyle.ACTION, 6)
	style.set_content_margin_all(36)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	panel.add_child(content)
	content.add_child(UiStyle.label("TIENDA DE PRUEBA: no se cobra dinero", 32, UiStyle.ERROR))
	var name: Label = UiStyle.label(product, 40)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size.x = 680.0
	content.add_child(name)
	content.add_child(UiStyle.label(price, 48, UiStyle.ACTION))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	content.add_child(row)
	var authorize: Button = _button(row, "Autorizar", true)
	UiStyle.primary(authorize)
	var cancel: Button = _button(row, "Cancelar", false)
	# Sin salida: desde cada botón solo se llega al otro.
	for index: int in 2:
		var other: NodePath = _buttons[index].get_path_to(_buttons[1 - index])
		for side: String in ["left", "right", "top", "bottom"]:
			_buttons[index].set("focus_neighbor_" + side, other)
		_buttons[index].focus_next = other
		_buttons[index].focus_previous = other
	_last = cancel
	get_viewport().gui_focus_changed.connect(_keep_focus)
	UiStyle.focus_later(cancel)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_decide(false)


func close() -> void:
	get_viewport().gui_focus_changed.disconnect(_keep_focus)
	get_parent().remove_child(self)
	if is_instance_valid(_previous) and _previous.is_inside_tree() \
			and _previous.is_visible_in_tree():
		_previous.grab_focus()
	queue_free()


func _keep_focus(control: Control) -> void:
	if _buttons.has(control):
		_last = control
	else:
		UiStyle.focus_later(_last)


func _button(parent: Control, text: String, authorized: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 76)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_decide.bind(authorized))
	parent.add_child(button)
	_buttons.append(button)
	return button


func _decide(authorized: bool) -> void:
	if _done:
		return
	_done = true
	decided.emit(authorized)
