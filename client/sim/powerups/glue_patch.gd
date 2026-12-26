class_name GluePatch
extends RefCounted
## Mancha de pegamento en el suelo, o nube a la altura de un avión.

var owner_id: int = 0
var powerup: int = 0
var position: Vector3 = Vector3.ZERO
var age_ticks: int = 0
## Vehículos ya afectados, un bit por id: cada uno se pega una sola vez.
var affected: int = 0


func duplicate_state() -> GluePatch:
	var copy := GluePatch.new()
	copy.owner_id = owner_id
	copy.powerup = powerup
	copy.position = position
	copy.age_ticks = age_ticks
	copy.affected = affected
	return copy
