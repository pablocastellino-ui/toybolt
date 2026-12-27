class_name MovableState
extends RefCounted
## Estado de un obstáculo suelto. Solo valores: entra al resumen por reflexión.

## Índice en la lista de lugares de la pista.
var id: int = 0
var position: Vector3 = Vector3.ZERO
var rotation: Quaternion = Quaternion.IDENTITY
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity: Vector3 = Vector3.ZERO
var sleeping: bool = true
## Pasos seguidos casi quieto y apoyado.
var rest_ticks: int = 0
## Se apartó de su lugar inicial.
var moved: bool = false
## Pasos dormido fuera de su lugar.
var lost_ticks: int = 0


func duplicate_state() -> MovableState:
	var copy := MovableState.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			copy.set(name, get(name))
	return copy
