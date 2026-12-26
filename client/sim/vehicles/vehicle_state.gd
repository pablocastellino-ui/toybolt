class_name VehicleState
extends RefCounted

enum Category { GROUND, AIR }

var id: int = 0
var category: Category = Category.GROUND
var position: Vector3 = Vector3.ZERO
var rotation: Quaternion = Quaternion.IDENTITY
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity: Vector3 = Vector3.ZERO
var integrity: int = 100
var grounded: bool = false
## Pasos de derrape acumulados (carga del turbo).
var drift_ticks: int = 0
var turbo_ticks: int = 0
## Pasos que faltan para reaparecer; 0 si no está reapareciendo.
var respawn_ticks: int = 0
## Velocidad de crucero del vehículo aéreo.
var cruise_speed: float = 0.0


func duplicate_state() -> VehicleState:
	var copy := VehicleState.new()
	copy.id = id
	copy.position = position
	copy.rotation = rotation
	copy.linear_velocity = linear_velocity
	copy.angular_velocity = angular_velocity
	copy.integrity = integrity
	copy.category = category
	copy.grounded = grounded
	copy.drift_ticks = drift_ticks
	copy.turbo_ticks = turbo_ticks
	copy.respawn_ticks = respawn_ticks
	copy.cruise_speed = cruise_speed
	return copy
