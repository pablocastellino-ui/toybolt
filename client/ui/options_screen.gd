extends Control
## Opciones gráficas (RF-83), destellos y efecto de velocidad (RF-75). Se abre desde la preparación y desde la pausa.

signal changed
signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const ControlsScreen: GDScript = preload("res://ui/controls_screen.gd")

const LEVEL_NAMES: Array[String] = ["Baja", "Media", "Alta"]
const REFLECTION_NAMES: Array[String] = ["Básicos", "Completos"]
const ANTIALIASING_NAMES: Array[String] = ["FXAA", "MSAA 2x", "MSAA 4x"]

var settings: GraphicsSettings
var audio: AudioDirector
## Sin ellos no se ofrece la pantalla de controles.
var controls: ControlSettings = null
## Sobre la carrera: a un costado y sin cartón, para ver los cambios.
var overlay: bool = false

var _level: Selector
var _shadows: Selector
var _reflections: Selector
var _antialiasing: Selector
var _scale: Selector
var _flashes: Selector
var _speed_effect: Selector
var _controls_button: Button
var _controls_screen: ControlsScreen = null


func _ready() -> void:
	var content: VBoxContainer = _overlay_panel() if overlay \
			else UiStyle.package_screen(self, 700.0)
	var title: Label = UiStyle.label("Opciones", 52, UiStyle.ACTION)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	_level = _selector(content, "Calidad", LEVEL_NAMES, func(index: int) -> void:
		settings.set_level(index as GraphicsQuality.Level))
	_shadows = _selector(content, "Sombras", LEVEL_NAMES, func(index: int) -> void:
		settings.shadows = index as GraphicsQuality.Level)
	_reflections = _selector(content, "Reflejos", REFLECTION_NAMES, func(index: int) -> void:
		settings.screen_reflections = index == 1)
	_antialiasing = _selector(content, "Antialiasing", ANTIALIASING_NAMES,
			func(index: int) -> void:
				settings.antialiasing = index as GraphicsQuality.Antialiasing)
	_scale = _selector(content, "Resolución", _percents(GraphicsSettings.SCALES),
			func(index: int) -> void: settings.scale_percent = GraphicsSettings.SCALES[index])
	_flashes = _selector(content, "Destellos", _percents(GraphicsSettings.FLASHES),
			func(index: int) -> void: settings.flashes_percent = GraphicsSettings.FLASHES[index])
	_speed_effect = _selector(content, "Efecto de velocidad",
			_percents(GraphicsSettings.SPEED_EFFECTS), func(index: int) -> void:
				settings.speed_effect_percent = GraphicsSettings.SPEED_EFFECTS[index])
	if controls != null:
		_controls_button = _button(content, "Controles", _open_controls)
	_button(content, "Restablecer", func() -> void:
		settings.reset()
		_apply_change())
	UiStyle.primary(_button(content, "Volver", _close))
	var hint: Label = UiStyle.label("Izquierda y derecha: cambiar.  Esc o B: volver.", 22,
			UiStyle.SECONDARY)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)
	_show_values()
	UiStyle.focus_later(_level)


func _unhandled_input(event: InputEvent) -> void:
	if _controls_screen != null:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		audio.play("click", AudioDirector.INTERFACE)
		_close()


func _close() -> void:
	closed.emit()


# Lo propio se oculta para que el foco no salga de los controles.
func _open_controls() -> void:
	for child: Node in get_children():
		(child as Control).hide()
	_controls_screen = ControlsScreen.new()
	_controls_screen.settings = controls
	_controls_screen.audio = audio
	_controls_screen.overlay = overlay
	_controls_screen.closed.connect(_close_controls)
	add_child(_controls_screen)


func _close_controls() -> void:
	remove_child(_controls_screen)
	_controls_screen.queue_free()
	_controls_screen = null
	for child: Node in get_children():
		(child as Control).show()
	_controls_button.grab_focus()


func _apply_change() -> void:
	settings.save()
	_show_values()
	changed.emit()


func _show_values() -> void:
	var names: PackedStringArray = PackedStringArray(LEVEL_NAMES)
	if settings.is_adjusted():
		names[settings.level] += " (ajustada)"
	_level.options = names
	_level.show_index(settings.level)
	_shadows.show_index(settings.shadows)
	_reflections.show_index(int(settings.screen_reflections))
	_antialiasing.show_index(settings.antialiasing)
	_scale.show_index(GraphicsSettings.SCALES.find(settings.scale_percent))
	_flashes.show_index(GraphicsSettings.FLASHES.find(settings.flashes_percent))
	_speed_effect.show_index(
			GraphicsSettings.SPEED_EFFECTS.find(settings.speed_effect_percent))


func _selector(parent: Control, title: String, values: Array, assign: Callable) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.changed.connect(func(index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE)
		assign.call(index)
		_apply_change())
	selector.focus_entered.connect(func() -> void:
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
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	return content


static func _percents(values: Array[int]) -> Array:
	return values.map(func(value: int) -> String: return "%d %%" % value)
