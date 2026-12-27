extends Control
## Medidor de daño: barra en degradé de verde a rojo que se llena de 0 % a 100 %.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

const BAR_SIZE: Vector2 = Vector2(280, 22)
const LOW: Color = UiStyle.OK
const MIDDLE: Color = UiStyle.ACTION
const HIGH: Color = Color("#E23B2E")
## Parte de la barra que se recorre por segundo: el golpe se ve subir.
const RATE: float = 1.2

## De 0 a 1.
var value: float = 0.0

var _shown: float = 0.0
var _texture: GradientTexture2D = GradientTexture2D.new()


func _init() -> void:
	custom_minimum_size = BAR_SIZE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([LOW, MIDDLE, HIGH])
	_texture.gradient = gradient
	_texture.width = 256
	_texture.height = 1


func _process(delta: float) -> void:
	if _shown != value:
		_shown = move_toward(_shown, value, RATE * delta)
		queue_redraw()


func _draw() -> void:
	var filled: float = BAR_SIZE.x * _shown
	draw_rect(Rect2(Vector2.ZERO, BAR_SIZE), UiStyle.INK.lightened(0.2))
	# El degradé completo queda insinuado: se ve cuánto falta para el rojo.
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, BAR_SIZE), false, Color(1, 1, 1, 0.28))
	draw_texture_rect_region(_texture, Rect2(0.0, 0.0, filled, BAR_SIZE.y),
			Rect2(0.0, 0.0, 256.0 * _shown, 1.0))
	draw_rect(Rect2(clampf(filled - 2.0, 0.0, BAR_SIZE.x - 4.0), -3.0, 4.0, BAR_SIZE.y + 6.0),
			UiStyle.CREAM)


static func color_at(damage: float) -> Color:
	return LOW.lerp(MIDDLE, damage * 2.0) if damage < 0.5 \
			else MIDDLE.lerp(HIGH, damage * 2.0 - 1.0)
