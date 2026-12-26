extends CanvasLayer
## Pausa: continuar, reiniciar o salir a la preparación.

signal restart_requested
signal quit_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var audio: AudioDirector
## En línea la carrera no se detiene ni se puede reiniciar.
var online: bool = false

var _resume: Button


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.INK, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.INK, UiStyle.CREAM, 5))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)
	var title: Label = UiStyle.label("Menú" if online else "Pausa", 52, UiStyle.ACTION)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	if online:
		var note: Label = UiStyle.label("La carrera sigue", 24, UiStyle.SECONDARY)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(note)
	_resume = _button(content, "Continuar", close)
	UiStyle.primary(_resume)
	if not online:
		_button(content, "Reiniciar", restart_requested.emit)
	_button(content, "Salir", quit_requested.emit)


func open() -> void:
	visible = true
	get_tree().paused = not online
	_resume.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 66)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
