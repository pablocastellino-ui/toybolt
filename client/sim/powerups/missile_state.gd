class_name MissileState
extends RefCounted

var id: int = 0
var owner_id: int = 0
## -1 si no había rival adelante.
var target_id: int = -1
var powerup: int = 0
var position: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.FORWARD
var track_offset: float = 0.0
## Altura de vuelo sobre la curva o el suelo.
var height: float = 0.0
## Los disparados desde un auto se pegan al suelo.
var hugs_ground: bool = true
var life_ticks: int = 0


func duplicate_state() -> MissileState:
	var copy := MissileState.new()
	copy.id = id
	copy.owner_id = owner_id
	copy.target_id = target_id
	copy.powerup = powerup
	copy.position = position
	copy.direction = direction
	copy.track_offset = track_offset
	copy.height = height
	copy.hugs_ground = hugs_ground
	copy.life_ticks = life_ticks
	return copy
