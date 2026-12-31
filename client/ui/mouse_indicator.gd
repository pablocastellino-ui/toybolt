extends Control
## Dónde está la palanca virtual del mouse: un marco y un punto.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const MouseStick: GDScript = preload("res://presentation/mouse_stick.gd")

const SIDE: float = 96.0
const DOT: float = 7.0

## Null sin mouse en uso: no se muestra.
var stick: MouseStick = null:
	set(value):
		stick = value
		visible = value != null


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _draw() -> void:
	if stick == null:
		return
	var half: Vector2 = size / 2.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.INK, 0.45))
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.CREAM, 0.6), false, 2.0)
	draw_line(half - Vector2(DOT, 0), half + Vector2(DOT, 0), Color(UiStyle.CREAM, 0.5), 2.0)
	draw_line(half - Vector2(0, DOT), half + Vector2(0, DOT), Color(UiStyle.CREAM, 0.5), 2.0)
	draw_circle(half + stick.offset * (half - Vector2(DOT, DOT)), DOT, UiStyle.ACTION)
