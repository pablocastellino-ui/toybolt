class_name VehicleInput
extends RefCounted

var throttle: float = 0.0
var brake: float = 0.0
var steer: float = 0.0
var pitch: float = 0.0
var drift: bool = false
var use_powerup: bool = false
var aim_back: bool = false
var respawn: bool = false


## Limita los rangos y anula los valores no finitos.
func sanitize() -> void:
	throttle = _clean(throttle, 0.0, 1.0)
	brake = _clean(brake, 0.0, 1.0)
	steer = _clean(steer, -1.0, 1.0)
	pitch = _clean(pitch, -1.0, 1.0)


static func _clean(value: float, minimum: float, maximum: float) -> float:
	if not is_finite(value):
		return 0.0
	return clampf(value, minimum, maximum)
