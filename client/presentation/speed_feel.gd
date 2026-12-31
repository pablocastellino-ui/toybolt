extends RefCounted
## Intensidad de la sensación de velocidad. Todos los efectos derivan de ella.

## Fracción de la velocidad máxima por debajo de la cual no hay efecto.
const START: float = 0.35
## Intensidad máxima, con el impulsor.
const LIMIT: float = 1.5
## Rapidez con que la intensidad sube y baja (1/s): un choque no la corta en seco.
const RISE: float = 5.0
const FALL: float = 2.2


## 0 hasta START, 1 en la velocidad máxima del vehículo y hasta LIMIT por encima de ella.
static func speed_ratio(speed: float, max_speed: float) -> float:
	if max_speed <= 0.0:
		return 0.0
	var ratio: float = speed / max_speed
	if ratio >= 1.0:
		return minf(ratio, LIMIT)
	var t: float = maxf(ratio - START, 0.0) / (1.0 - START)
	# Cúbica que arranca plana y llega a 1 con la misma pendiente que sigue con el impulsor.
	return t * t * (2.35 - 1.35 * t)


## Acerca la intensidad mostrada a la que corresponde.
static func damp(current: float, target: float, delta: float) -> float:
	var rate: float = RISE if target > current else FALL
	var value: float = lerpf(current, target, 1.0 - exp(-rate * delta))
	return 0.0 if target == 0.0 and value < 0.002 else value
