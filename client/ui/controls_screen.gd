extends Control
## Controles de teclado y mouse (RF-72). Se abre desde las opciones.

signal changed
signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

const WAITING_TEXT: String = "Pulsa una tecla o botón…"
const MODE_NAMES: Array[String] = ["Desactivado", "Aviones y naves", "Todos los vehículos"]
const RETURN_NAMES: Array[String] = ["No", "Suave", "Rápido"]
## En el orden de ControlSettings.DIRECTIONS.
const DIRECTION_TITLES: Array[String] = ["Mover a la izquierda", "Mover a la derecha",
		"Mover arriba", "Mover abajo"]
## En el orden de ControlSettings.MOUSE_TARGETS.
const TARGET_NAMES: Array[String] = ["Nada", "Girar a la izquierda", "Girar a la derecha",
		"Subir", "Bajar", "Acelerar", "Frenar"]
const NAME_WIDTH: float = 330.0
const SLOT_WIDTH: float = 300.0
const LIST_SIZE: Vector2 = Vector2(970.0, 620.0)

var settings: ControlSettings
var audio: AudioDirector
## Sobre la carrera: a un costado y sin cartón.
var overlay: bool = false

## Botones de cada acción: principal y alternativa.
var slots: Dictionary[String, Array] = {}
var mode: Selector
var directions: Dictionary[String, Selector] = {}
var sensitivity: Selector
var mouse_return: Selector
var message: Label
var back: Button

## [acción, casilla] que espera una entrada; vacío si no se está capturando.
var _capturing: Array = []
## Entradas ya usadas cuya liberación tampoco debe llegar a los botones.
var _swallowed: Array[String] = []
## Filas en orden de foco.
var _rows: Array[Array] = []


func _ready() -> void:
	var content: VBoxContainer = _overlay_panel() if overlay \
			else UiStyle.package_screen(self, LIST_SIZE.x + 80.0)
	content.add_theme_constant_override("separation", 12)
	var title: Label = UiStyle.label("Controles", 52, UiStyle.ACTION)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = LIST_SIZE
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	# Con margen para que no se recorte el marco del foco.
	var padding := MarginContainer.new()
	padding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "right", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 6)
	scroll.add_child(padding)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	padding.add_child(list)
	_build_keys(list)
	_build_mouse(list)
	message = UiStyle.label(" ", 22, UiStyle.ACTION)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.clip_text = true
	content.add_child(message)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	content.add_child(footer)
	var reset: Button = _button(footer, "Restablecer", func() -> void:
		settings.reset()
		message.text = "Controles de fábrica."
		_apply_change())
	back = _button(footer, "Volver", _close)
	UiStyle.primary(back)
	_rows.append([reset, back])
	var hint: Label = UiStyle.label(
			"Supr o Retroceso: vaciar la casilla.  Esc o B: cancelar o volver.", 22,
			UiStyle.SECONDARY)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)
	_show_values()
	_link_focus()
	UiStyle.focus_later(slots[ControlSettings.ACTIONS.keys()[0]][0])


func is_capturing() -> bool:
	return not _capturing.is_empty()


# Antes que la interfaz: lo capturado no debe pulsar botones ni cerrar nada.
func _input(event: InputEvent) -> void:
	var id: String = _input_id(event)
	if not id.is_empty() and _swallowed.has(id):
		get_viewport().set_input_as_handled()
		if not event.is_pressed():
			_swallowed.erase(id)
		return
	if not is_capturing() or event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if id.is_empty() or not event.is_pressed() or event.is_echo():
		return
	_swallowed.append(id)
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		message.text = " "
		_stop_capture()
		return
	# Del mando solo interesa cancelar.
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	var code: int = ControlSettings.event_code(event)
	if code == ControlSettings.EMPTY or not ControlSettings.is_allowed(code):
		message.text = "Esa entrada no se puede asignar."
		return
	_assign(code)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		audio.play("click", AudioDirector.INTERFACE)
		_close()


static func _input_id(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key %d" % ControlSettings.event_code(event)
	if event is InputEventMouseButton:
		return "mouse %d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton:
		return "joy %d" % (event as InputEventJoypadButton).button_index
	return ""


func _close() -> void:
	closed.emit()


func _start_capture(action: String, slot: int) -> void:
	_capturing = [action, slot]
	message.text = "Esc o B cancela."
	(slots[action][slot] as Button).text = WAITING_TEXT


func _stop_capture() -> void:
	_capturing = []
	_show_values()


func _assign(code: int) -> void:
	var action: String = _capturing[0]
	var slot: int = _capturing[1]
	var other: Array = settings.find(code)
	var previous: int = settings.binding(action, slot)
	message.text = " "
	if not other.is_empty() and other != _capturing:
		message.text = "«%s» estaba en %s; allí queda «%s»." % [ControlSettings.code_text(code),
				ControlSettings.ACTIONS[other[0]], ControlSettings.code_text(previous)]
	settings.assign(action, slot, code)
	_capturing = []
	audio.play("click", AudioDirector.INTERFACE)
	_apply_change()


func _clear(action: String, slot: int) -> void:
	settings.assign(action, slot, ControlSettings.EMPTY)
	message.text = " "
	audio.play("click", AudioDirector.INTERFACE)
	_apply_change()


func _apply_change() -> void:
	settings.apply()
	settings.save()
	_show_values()
	changed.emit()


func _show_values() -> void:
	for action: String in slots:
		for slot: int in ControlSettings.SLOTS:
			(slots[action][slot] as Button).text = settings.slot_text(action, slot)
	mode.show_index(settings.mouse_mode)
	for direction: String in directions:
		directions[direction].show_index(
				ControlSettings.MOUSE_TARGETS.find(settings.direction(direction)))
	sensitivity.show_index(ControlSettings.SENSITIVITIES.find(settings.sensitivity_percent))
	mouse_return.show_index(settings.mouse_return)


func _build_keys(list: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	list.add_child(header)
	for column: Array in [["Acción", NAME_WIDTH], ["Principal", SLOT_WIDTH],
			["Alternativa", SLOT_WIDTH]]:
		var label: Label = UiStyle.label(column[0], 22, UiStyle.SECONDARY)
		label.custom_minimum_size.x = column[1]
		header.add_child(label)
	for action: String in ControlSettings.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		var caption: Label = UiStyle.label(ControlSettings.ACTIONS[action], 26)
		caption.custom_minimum_size.x = NAME_WIDTH
		row.add_child(caption)
		var buttons: Array = []
		for slot: int in ControlSettings.SLOTS:
			var button: Button = _button(row, "", _start_capture.bind(action, slot))
			button.custom_minimum_size = Vector2(SLOT_WIDTH, 54)
			button.size_flags_horizontal = Control.SIZE_FILL
			button.clip_text = true
			button.gui_input.connect(_on_slot_input.bind(action, slot))
			buttons.append(button)
		slots[action] = buttons
		_rows.append(buttons)


func _on_slot_input(event: InputEvent, action: String, slot: int) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or is_capturing():
		return
	var code: int = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_DELETE or code == KEY_BACKSPACE:
		accept_event()
		_clear(action, slot)


func _build_mouse(list: VBoxContainer) -> void:
	list.add_child(UiStyle.label("Mouse", 36, UiStyle.ACTION))
	mode = _selector(list, "Usar el mouse", MODE_NAMES, func(index: int) -> void:
		settings.mouse_mode = index as ControlSettings.MouseMode)
	for index: int in ControlSettings.DIRECTIONS.size():
		var direction: String = ControlSettings.DIRECTIONS[index]
		directions[direction] = _selector(list, DIRECTION_TITLES[index], TARGET_NAMES,
				func(target: int) -> void:
					settings.set_direction(direction, ControlSettings.MOUSE_TARGETS[target]))
	sensitivity = _selector(list, "Sensibilidad",
			ControlSettings.SENSITIVITIES.map(
					func(value: int) -> String: return "%d %%" % value),
			func(index: int) -> void:
				settings.sensitivity_percent = ControlSettings.SENSITIVITIES[index])
	mouse_return = _selector(list, "Retorno al centro", RETURN_NAMES, func(index: int) -> void:
		settings.mouse_return = index as ControlSettings.MouseReturn)


func _selector(parent: Control, title: String, values: Array, assign: Callable) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.changed.connect(func(index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE)
		message.text = " "
		assign.call(index)
		_apply_change())
	parent.add_child(selector)
	_rows.append([selector])
	return selector


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 62)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button


# Vecinos explícitos: lo desplazado fuera de la lista confunde al foco automático.
func _link_focus() -> void:
	var count: int = _rows.size()
	for index: int in count:
		var row: Array = _rows[index]
		for column: int in row.size():
			var control: Control = row[column]
			var above: Array = _rows[posmod(index - 1, count)]
			var below: Array = _rows[(index + 1) % count]
			control.focus_neighbor_top = control.get_path_to(
					above[mini(column, above.size() - 1)])
			control.focus_neighbor_bottom = control.get_path_to(
					below[mini(column, below.size() - 1)])
			control.focus_neighbor_left = control.get_path_to(row[maxi(0, column - 1)])
			control.focus_neighbor_right = control.get_path_to(
					row[mini(row.size() - 1, column + 1)])
			control.focus_previous = control.get_path_to(
					row[column - 1] if column > 0 else above[above.size() - 1])
			control.focus_next = control.get_path_to(
					row[column + 1] if column + 1 < row.size() else below[0])


func _overlay_panel() -> VBoxContainer:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.theme()
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_right", 48)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style: StyleBoxFlat = UiStyle.box(UiStyle.INK, UiStyle.CREAM, 5)
	style.set_content_margin_all(32)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	var content := VBoxContainer.new()
	panel.add_child(content)
	return content
