class_name RaceState
extends RefCounted

enum Phase { WAITING, RUNNING, FINISHED }

var tick: int = 0
var phase: Phase = Phase.WAITING
var vehicles: Array[VehicleState] = []


## SHA-256 del estado. Todo campo nuevo debe agregarse aquí.
func digest() -> String:
	var buffer := StreamPeerBuffer.new()
	buffer.put_64(tick)
	buffer.put_u8(phase)
	buffer.put_u32(vehicles.size())
	for vehicle: VehicleState in vehicles:
		buffer.put_64(vehicle.id)
		_put_vector3(buffer, vehicle.position)
		buffer.put_float(vehicle.rotation.x)
		buffer.put_float(vehicle.rotation.y)
		buffer.put_float(vehicle.rotation.z)
		buffer.put_float(vehicle.rotation.w)
		_put_vector3(buffer, vehicle.linear_velocity)
		_put_vector3(buffer, vehicle.angular_velocity)
		buffer.put_64(vehicle.integrity)
		buffer.put_u8(vehicle.category)
		buffer.put_u8(int(vehicle.grounded))
		buffer.put_64(vehicle.drift_ticks)
		buffer.put_64(vehicle.turbo_ticks)
		buffer.put_64(vehicle.respawn_ticks)
		buffer.put_float(vehicle.cruise_speed)
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(buffer.data_array)
	return context.finish().hex_encode()


static func _put_vector3(buffer: StreamPeerBuffer, value: Vector3) -> void:
	buffer.put_float(value.x)
	buffer.put_float(value.y)
	buffer.put_float(value.z)
