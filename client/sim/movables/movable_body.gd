class_name MovableBody
extends RefCounted
## Datos derivados de un obstáculo durante un paso; no forman parte del estado.

var state: MovableState
var def: MovableDef
var basis: Basis
var inv_mass: float = 0.0
var inv_inertia: Basis = Basis.from_scale(Vector3.ZERO)
var supported: bool = false
## Normal del último apoyo.
var ground: Vector3 = Vector3.ZERO


## Un cuerpo fijo tiene masa infinita.
func _init(body_state: MovableState, body_def: MovableDef, fixed: bool = false) -> void:
	state = body_state
	def = body_def
	basis = Basis(state.rotation)
	if not fixed:
		release()


func release() -> void:
	inv_mass = 1.0 / def.mass
	var inverse: Vector3 = Vector3.ONE / MovableShape.inertia(def)
	inv_inertia = basis * Basis.from_scale(inverse) * basis.transposed()


func velocity_at(arm: Vector3) -> Vector3:
	return state.linear_velocity + state.angular_velocity.cross(arm)


func apply(impulse: Vector3, arm: Vector3) -> void:
	state.linear_velocity += impulse * inv_mass
	state.angular_velocity += inv_inertia * arm.cross(impulse)


## Inversa de la masa efectiva ante un impulso en esa dirección.
func compliance(direction: Vector3, arm: Vector3) -> float:
	return inv_mass + (inv_inertia * arm.cross(direction)).cross(arm).dot(direction)
