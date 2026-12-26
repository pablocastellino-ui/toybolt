class_name RaceEvent
extends RefCounted

enum Type { RACE_STARTED, RACE_FINISHED }

var tick: int
var type: Type
var vehicle_id: int


func _init(event_tick: int, event_type: Type, event_vehicle_id: int = -1) -> void:
	tick = event_tick
	type = event_type
	vehicle_id = event_vehicle_id
