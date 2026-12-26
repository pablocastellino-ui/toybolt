class_name CapsuleSpot
extends RefCounted
## Punto de la pista donde hay una cápsula.

enum Type { POWERUP, REPAIR }

var position: Vector3 = Vector3.ZERO
var type: Type = Type.POWERUP


func _init(spot_position: Vector3 = Vector3.ZERO, spot_type: Type = Type.POWERUP) -> void:
	position = spot_position
	type = spot_type
