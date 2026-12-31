class_name HazardPatch
extends RefCounted
## Charco de napalm, nube de humo o mina puesta en el escenario.

var owner_id: int = 0
var powerup: int = 0
var position: Vector3 = Vector3.ZERO
var age_ticks: int = 0
## Vehículos ya afectados, un bit por id: cada charco o estela lo afecta una sola vez.
var affected: int = 0


func duplicate_state() -> HazardPatch:
	var copy := HazardPatch.new()
	copy.owner_id = owner_id
	copy.powerup = powerup
	copy.position = position
	copy.age_ticks = age_ticks
	copy.affected = affected
	return copy
