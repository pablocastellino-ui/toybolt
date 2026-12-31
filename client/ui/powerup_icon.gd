extends Control
## Casilla de powerup: color y forma por tipo (docs/direccion-visual.md, sección 3).

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

const COLORS: Dictionary[PowerupDef.Type, Color] = {
	PowerupDef.Type.ATTACK: Color("#DA2A11"),
	PowerupDef.Type.DEFENSE: Color("#146ACB"),
	PowerupDef.Type.MOBILITY: Color("#F7C019"),
	PowerupDef.Type.TRAP: Color("#571F69"),
	PowerupDef.Type.SPECIAL: Color("#F7F5F0"),
}
const NAMES: Dictionary[StringName, String] = {
	&"guided_missile": "Misil", &"armor": "Blindaje", &"rocket_booster": "Cohete",
	&"napalm": "Napalm", &"smoke_screen": "Humo", &"machine_gun": "Metralla",
	&"cannon": "Cañón", &"countermeasures": "Bengalas", &"jump_jet": "Salto", &"mines": "Minas",
	&"emp": "Pulso", &"airstrike": "Bombardeo",
}

var _def: PowerupDef


func _init() -> void:
	custom_minimum_size = Vector2(130, 140)


func show_powerup(def: PowerupDef) -> void:
	if def != _def:
		_def = def
		queue_redraw()


func _draw() -> void:
	draw_style_box(UiStyle.box(Color(UiStyle.INK, 0.82), UiStyle.SECONDARY, 2),
			Rect2(Vector2.ZERO, size))
	var font: Font = get_theme_default_font()
	var text: String = "Vacío" if _def == null else NAMES.get(_def.id, String(_def.id))
	draw_string(font, Vector2(0, size.y - 14), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22,
			UiStyle.SECONDARY if _def == null else UiStyle.CREAM)
	if _def == null:
		return
	var points: PackedVector2Array = _shape(_def.type)
	var middle := Vector2(size.x * 0.5, 56.0)
	for index: int in points.size():
		points[index] = middle + points[index] * 40.0
	draw_colored_polygon(points, COLORS[_def.type])
	points.append(points[0])
	draw_polyline(points, UiStyle.CREAM, 4.0, true)


# Vértices en el cuadrado de -1 a 1.
static func _shape(type: PowerupDef.Type) -> PackedVector2Array:
	match type:
		PowerupDef.Type.ATTACK:
			return PackedVector2Array([Vector2(0, -1), Vector2(1, 0.8), Vector2(-1, 0.8)])
		PowerupDef.Type.DEFENSE:
			return PackedVector2Array([Vector2(-0.85, -0.85), Vector2(0.85, -0.85),
					Vector2(0.85, 0.1), Vector2(0, 1), Vector2(-0.85, 0.1)])
		PowerupDef.Type.MOBILITY:
			return PackedVector2Array([Vector2(-1, -0.9), Vector2(0, 0), Vector2(0, -0.9),
					Vector2(1, 0), Vector2(0, 0.9), Vector2(0, 0), Vector2(-1, 0.9),
					Vector2(-0.35, 0)])
		PowerupDef.Type.TRAP:
			return PackedVector2Array([Vector2(0, -1), Vector2(0.85, 0), Vector2(0, 1),
					Vector2(-0.85, 0)])
	var star := PackedVector2Array()
	for index: int in 10:
		var radius: float = 1.0 if index % 2 == 0 else 0.45
		star.append(Vector2.from_angle(TAU * index / 10.0 - PI / 2.0) * radius)
	return star
