class_name VehicleStats
extends Resource

const MIN_VALUE: int = 1
const MAX_VALUE: int = 10
const TOTAL_POINTS: int = 20

@export_range(1, 10) var speed: int = 5
@export_range(1, 10) var acceleration: int = 5
@export_range(1, 10) var handling: int = 5
@export_range(1, 10) var weight: int = 5


func total() -> int:
	return speed + acceleration + handling + weight


func is_valid() -> bool:
	for value: int in [speed, acceleration, handling, weight]:
		if value < MIN_VALUE or value > MAX_VALUE:
			return false
	return total() == TOTAL_POINTS
