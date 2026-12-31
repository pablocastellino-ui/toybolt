extends CanvasLayer
## Pausa: continuar, reiniciar, opciones o salir a la preparación.

signal restart_requested
signal quit_requested
signal settings_changed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const OptionsScreen: GDScript = preload("res://ui/options_screen.gd")

var audio: AudioDirector
var settings: GraphicsSettings
var controls: ControlSettings = null
## En línea la carrera no se detiene ni se puede reiniciar.
var online: bool = false

var _resume: Button
var _options_button: Button
var _shade: ColorRect
var _menu: CenterContainer
var _options: OptionsScreen = null


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	_shade = ColorRect.new()
	_shade.color = Color(UiStyle.INK, 0.6)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_shade)
	_menu = CenterContainer.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_menu)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.INK, UiStyle.CREAM, 5))
	_menu.add_child(panel)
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
	_options_button = _button(content, "Opciones", _open_options)
	_button(content, "Salir", quit_requested.emit)


func open() -> void:
	visible = true
	get_tree().paused = not online
	_resume.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and _options == null and (event.is_action_pressed("pause")
			or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


# El menú se oculta para que el foco no salga de las opciones; el velo, para ver los cambios.
func _open_options() -> void:
	_menu.hide()
	_shade.hide()
	_options = OptionsScreen.new()
	_options.settings = settings
	_options.controls = controls
	_options.audio = audio
	_options.overlay = true
	_options.changed.connect(settings_changed.emit)
	_options.closed.connect(_close_options)
	_menu.get_parent().add_child(_options)


func _close_options() -> void:
	_options.queue_free()
	_options = null
	_menu.show()
	_shade.show()
	_options_button.grab_focus()


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 66)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
