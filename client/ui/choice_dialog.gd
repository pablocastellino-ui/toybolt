extends CanvasLayer
## Pregunta o menú encima de lo que haya: un texto y botones. Sirve con teclado, mando y
## ratón. Como aviso (banner) no toma el foco hasta pulsar Esc o Start, para no responder
## sin querer mientras se conduce.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

## Para saber si hay un diálogo encima (la carrera suelta el mouse).
const GROUP: StringName = &"choice_dialog"

var title: String = ""
var message: String = ""
var audio: AudioDirector = null
## Cada opción: {"text": String, "action": Callable, "primary": bool}.
var choices: Array[Dictionary] = []
## Al pulsar Esc o B.
var cancel: Callable = Callable()
var banner: bool = false
## Segundos antes de tomar el foco, para que una tecla ya pulsada no elija.
var focus_delay: float = 0.0

var buttons: Array[Button] = []

var _previous: Control = null
var _wait: float = 0.0
var _armed: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous = get_viewport().gui_get_focus_owner()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	if banner:
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var holder: Control
	if banner:
		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
		margin.add_theme_constant_override("margin_top", 120)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(margin)
		holder = margin
	else:
		var shade := ColorRect.new()
		shade.color = Color(UiStyle.INK, 0.7)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(shade)
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(center)
		holder = center
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 720.0
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.INK, UiStyle.CREAM, 5))
	holder.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	for text: String in [title, message]:
		if text.is_empty():
			continue
		var label: Label = UiStyle.label(text, 40 if text == title else 28,
				UiStyle.ACTION if text == title else UiStyle.CREAM)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = 690.0
		content.add_child(label)
	for choice: Dictionary in choices:
		var button := Button.new()
		button.text = choice["text"]
		button.custom_minimum_size = Vector2(0, 62)
		if choice.get("primary", false):
			UiStyle.primary(button)
		button.pressed.connect(_choose.bind(choice["action"]))
		content.add_child(button)
		buttons.append(button)
	if banner:
		var hint: Label = UiStyle.label("Esc o Start para elegir", 22, UiStyle.SECONDARY)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(hint)
	_keep_focus_inside()
	_wait = focus_delay
	if not banner and focus_delay <= 0.0:
		_arm()


func _process(delta: float) -> void:
	if banner or _armed:
		return
	_wait -= delta
	if _wait <= 0.0 and not Input.is_action_pressed("ui_accept"):
		_arm()


func _input(event: InputEvent) -> void:
	var back: bool = event.is_action_pressed("ui_cancel")
	if not back and not event.is_action_pressed("pause"):
		return
	get_viewport().set_input_as_handled()
	if banner:
		if _armed:
			_armed = false
			get_viewport().gui_release_focus()
		else:
			_arm()
	elif back and cancel.is_valid():
		_choose(cancel)


## Si espera una elección: siempre, salvo un aviso que todavía no tomó el foco.
func holds_mouse() -> bool:
	return not banner or _armed


## Cierra y devuelve el foco a donde estaba.
func close() -> void:
	if is_queued_for_deletion():
		return
	var previous: Control = _previous
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()
	if is_instance_valid(previous) and previous.is_inside_tree() and previous.is_visible_in_tree():
		previous.grab_focus()


func _arm() -> void:
	_armed = true
	if not buttons.is_empty():
		UiStyle.focus_later(buttons[0])


func _choose(action: Callable) -> void:
	if audio != null:
		audio.play("click", AudioDirector.INTERFACE)
	close()
	if action.is_valid():
		action.call()


func _keep_focus_inside() -> void:
	var count: int = buttons.size()
	for index: int in count:
		var button: Button = buttons[index]
		var self_path := NodePath(".")
		button.focus_neighbor_left = self_path
		button.focus_neighbor_right = self_path
		# Las rutas se calculan cuando todos están en el árbol.
		var next: NodePath = button.get_path_to(buttons[(index + 1) % count])
		var before: NodePath = button.get_path_to(buttons[posmod(index - 1, count)])
		button.focus_neighbor_bottom = next
		button.focus_neighbor_top = before
		button.focus_next = next
		button.focus_previous = before
