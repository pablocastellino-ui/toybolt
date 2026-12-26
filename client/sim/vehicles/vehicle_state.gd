class_name VehicleState
extends RefCounted

var id: int = 0
var position: Vector3 = Vector3.ZERO
var rotation: Quaternion = Quaternion.IDENTITY
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity: Vector3 = Vector3.ZERO
var integrity: int = 100


func duplicate_state() -> VehicleState:
	var copy := VehicleState.new()
	copy.id = id
	copy.position = position
	copy.rotation = rotation
	copy.linear_velocity = linear_velocity
	copy.angular_velocity = angular_velocity
	copy.integrity = integrity
	return copy
