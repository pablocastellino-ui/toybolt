extends RefCounted
## Palanca virtual que se mueve con el mouse: acumula el desplazamiento y lo convierte en
## cuánto se pide cada acción, según las direcciones asignadas.

const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")

## Píxeles de mouse, al 100 % de sensibilidad, desde el centro hasta el tope.
const FULL_PIXELS: float = 350.0
## En vertical hace falta menos recorrido: la altura responde antes.
const FULL_PIXELS_VERTICAL: float = 220.0
const DEAD_ZONE: float = 0.05
## Rapidez del retorno al centro por segundo, en el orden de MouseReturn.
const RETURN_RATES: Array[float] = [0.0, 1.5, 5.0]

var settings: ControlSettings
## Desplazamiento en [-1, 1] por eje; y crece hacia abajo, como en pantalla.
var offset: Vector2 = Vector2.ZERO


func _init(control_settings: ControlSettings) -> void:
	settings = control_settings


func add_motion(relative: Vector2) -> void:
	offset += relative / Vector2(FULL_PIXELS, FULL_PIXELS_VERTICAL) \
			* (settings.sensitivity_percent / 100.0)
	offset = offset.clamp(-Vector2.ONE, Vector2.ONE)


func advance(delta: float) -> void:
	offset *= exp(-RETURN_RATES[settings.mouse_return] * delta)


func reset() -> void:
	offset = Vector2.ZERO


## Cuánto pide el mouse esa acción, de 0 a 1.
func strength(action: String) -> float:
	var amounts: Dictionary[String, float] = {
		"left": -offset.x, "right": offset.x, "up": -offset.y, "down": offset.y,
	}
	var result: float = 0.0
	for name: String in amounts:
		if settings.direction(name) == action:
			result = maxf(result, amounts[name])
	# Reescalada para que no haya un salto al salir de la zona muerta.
	return maxf(0.0, result - DEAD_ZONE) / (1.0 - DEAD_ZONE)
