class_name NetSmoothing
extends RefCounted
## Error visual de cada vehículo: lo que se dibuja se desvía de lo predicho y
## converge. Nunca toca la simulación.

## Constante de tiempo: en 120 ms queda el 5 % del error.
const TIME_CONSTANT: float = 0.04
## Un error mayor se corrige de inmediato.
const SNAP_DISTANCE: float = 15.0

var offsets: PackedVector3Array = PackedVector3Array()
var rotations: Array[Quaternion] = []


func _init(vehicles: int) -> void:
	offsets.resize(vehicles)
	rotations.resize(vehicles)
	rotations.fill(Quaternion.IDENTITY)


## Registra que el vehículo dibujado pasa de un estado a otro. Devuelve true si
## la diferencia es tan grande que se salta sin suavizar.
func correct(id: int, before: VehicleState, after: VehicleState) -> bool:
	return correct_pose(id, before.position, before.rotation, after.position, after.rotation)


func correct_pose(id: int, from: Vector3, from_rotation: Quaternion, to: Vector3,
		to_rotation: Quaternion) -> bool:
	var offset: Vector3 = offsets[id] + from - to
	if offset.length() > SNAP_DISTANCE:
		reset(id)
		return true
	offsets[id] = offset
	rotations[id] = (rotations[id] * from_rotation * to_rotation.inverse()).normalized()
	return false


func reset(id: int) -> void:
	offsets[id] = Vector3.ZERO
	rotations[id] = Quaternion.IDENTITY


func decay(delta: float) -> void:
	var keep: float = exp(-delta / TIME_CONSTANT)
	for id: int in offsets.size():
		offsets[id] *= keep
		rotations[id] = Quaternion.IDENTITY.slerp(rotations[id], keep)
