class_name PowerupOdds
extends Resource
## Probabilidad por tipo según la posición en una carrera de 8.
## Cada franja sigue el orden de PowerupDef.Type y suma 100.

const SCALE: int = 8

@export var front: PackedInt32Array = PackedInt32Array()
@export var middle: PackedInt32Array = PackedInt32Array()
@export var back: PackedInt32Array = PackedInt32Array()


## Lleva la posición de una carrera de n participantes a la escala de 8.
static func scaled_position(position: int, participants: int) -> int:
	return 1 + roundi((position - 1) * float(SCALE - 1) / maxi(1, participants - 1))


func band(scaled: int) -> PackedInt32Array:
	if scaled <= 2:
		return front
	return middle if scaled <= 5 else back


## Elige un tipo entre los disponibles, renormalizando su peso. -1 si ninguno puede salir.
func roll(scaled: int, available: PackedInt32Array, random: RandomNumberGenerator) -> int:
	var weights: PackedInt32Array = band(scaled)
	var total: int = 0
	for type: int in available:
		total += weights[type]
	if total <= 0:
		return -1
	var pick: int = random.randi_range(1, total)
	for type: int in available:
		pick -= weights[type]
		if pick <= 0:
			return type
	return -1
