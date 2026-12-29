extends RefCounted
## Colores, tema y piezas comunes de la interfaz (docs/direccion-visual.md, sección 5).

const INK: Color = Color("#1B2430")
const CREAM: Color = Color("#F6EFE0")
const ACTION: Color = Color("#FFC91F")
const SECONDARY: Color = Color("#A9B4C0")
const ERROR: Color = Color("#FF6B57")
const OK: Color = Color("#4CC98F")
const CARDBOARD: Color = Color("#B39670")
## Tipografías del menú principal (licencia OFL, en assets/fonts).
const TITLE_FONT: FontFile = preload("res://assets/fonts/BowlbyOne-Regular.ttf")
const TEXT_FONT: FontFile = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const BOLD_FONT: FontFile = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")


static func theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 28
	theme.set_color("font_color", "Label", CREAM)
	theme.set_stylebox("normal", "Button", box(INK, SECONDARY, 2))
	theme.set_stylebox("hover", "Button", box(INK.lightened(0.12), CREAM, 2))
	theme.set_stylebox("pressed", "Button", box(INK.lightened(0.2), ACTION, 4))
	# El foco se dibuja encima: un marco amarillo grueso.
	var focus: StyleBoxFlat = box(Color.TRANSPARENT, ACTION, 6)
	focus.draw_center = false
	focus.set_expand_margin_all(4)
	theme.set_stylebox("focus", "Button", focus)
	for name: String in ["font_color", "font_hover_color", "font_focus_color",
			"font_pressed_color"]:
		theme.set_color(name, "Button", CREAM)
	theme.set_stylebox("normal", "LineEdit", box(INK.lightened(0.08), SECONDARY, 2))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", CREAM)
	return theme


## El tema común con la tipografía del menú principal.
static func menu_theme() -> Theme:
	var result: Theme = theme()
	result.default_font = TEXT_FONT
	return result


## Menos margen en los botones y letra menor, para las pantallas con muchas filas.
static func compact(theme: Theme) -> void:
	theme.default_font_size = 24
	for name: String in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = theme.get_stylebox(name, "Button").duplicate()
		style.content_margin_top = 6.0
		style.content_margin_bottom = 6.0
		theme.set_stylebox(name, "Button", style)
	var field: StyleBoxFlat = theme.get_stylebox("normal", "LineEdit").duplicate()
	field.content_margin_top = 6.0
	field.content_margin_bottom = 6.0
	theme.set_stylebox("normal", "LineEdit", field)


static func box(fill: Color, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	return style


static func label(text: String, size: int, color: Color = CREAM) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result


## Enfoca al terminar el fotograma. La pantalla puede haberse reemplazado antes.
static func focus_later(control: Control) -> void:
	(func() -> void:
		if control.is_inside_tree():
			control.grab_focus()).call_deferred()


## Botón de acción principal: amarillo con texto tinta.
static func primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", box(ACTION, INK, 3))
	button.add_theme_stylebox_override("hover", box(ACTION.lightened(0.2), INK, 3))
	button.add_theme_stylebox_override("pressed", box(ACTION.darkened(0.15), INK, 3))
	var focus: StyleBoxFlat = box(Color.TRANSPARENT, CREAM, 6)
	focus.draw_center = false
	focus.set_expand_margin_all(7)
	button.add_theme_stylebox_override("focus", focus)
	for name: String in ["font_color", "font_hover_color", "font_focus_color",
			"font_pressed_color"]:
		button.add_theme_color_override(name, INK)


## Pantalla de cartón con una etiqueta de tinta centrada; devuelve su contenido.
static func package_screen(root: Control, width: float) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	var background := ColorRect.new()
	background.color = CARDBOARD
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	# Troquel: un marco punteado alrededor del cartón.
	var cut := Control.new()
	cut.set_anchors_preset(Control.PRESET_FULL_RECT)
	cut.draw.connect(func() -> void:
		var rect := Rect2(Vector2(28, 28), cut.size - Vector2(56, 56))
		var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y),
				rect.end, Vector2(rect.position.x, rect.end.y)]
		for index: int in 4:
			cut.draw_dashed_line(corners[index], corners[(index + 1) % 4],
					INK, 4.0, 18.0))
	root.add_child(cut)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	var style: StyleBoxFlat = box(INK, CREAM, 6)
	style.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	return content
