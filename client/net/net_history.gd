class_name NetHistory
extends RefCounted
## Estados predichos de los últimos pasos, por vehículo.

const SIZE: int = 128

var _vehicles: int = 0
var _entries: Array[VehicleState] = []
var _ticks: PackedInt64Array = PackedInt64Array()


func _init(vehicles: int) -> void:
	_vehicles = vehicles
	_entries.resize(vehicles * SIZE)
	_ticks.resize(vehicles * SIZE)
	clear()


func clear() -> void:
	_ticks.fill(-1)


func put(tick: int, vehicle: VehicleState) -> void:
	var slot: int = vehicle.id * SIZE + posmod(tick, SIZE)
	_entries[slot] = vehicle.duplicate_state()
	_ticks[slot] = tick


## El estado guardado (se puede modificar), o null.
func at(id: int, tick: int) -> VehicleState:
	var slot: int = id * SIZE + posmod(tick, SIZE)
	return _entries[slot] if _ticks[slot] == tick else null
