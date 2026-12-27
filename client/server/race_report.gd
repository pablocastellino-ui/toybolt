extends RefCounted
## Resume una carrera a partir de sus eventos.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")

const CAUSES: Array[String] = ["none", "manual", "fall", "stuck", "wreck"]

var respawns: Dictionary[String, int] = {"manual": 0, "fall": 0, "stuck": 0, "wreck": 0}
var used: Dictionary[String, int] = {}
var hits: Dictionary[String, int] = {}
var absorbed: Dictionary[String, int] = {}
var movable_hits: int = 0


func add(events: Array[RaceEvent]) -> void:
	for event: RaceEvent in events:
		match event.type:
			RaceEvent.Type.RESPAWN_STARTED:
				_count(respawns, CAUSES[event.value])
			RaceEvent.Type.POWERUP_USED:
				_count(used, event.powerup)
			RaceEvent.Type.HIT:
				_count(hits, event.powerup)
			RaceEvent.Type.HIT_ABSORBED:
				_count(absorbed, event.powerup)
			RaceEvent.Type.MOVABLE_HIT:
				movable_hits += 1


## Clasificación ordenada por puesto, con los datos de cada vehículo.
func classification(simulation: RaceSimulation) -> Array:
	var rows: Array = []
	var vehicles: Array[VehicleState] = simulation.state.vehicles.duplicate()
	vehicles.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		return a.race_position < b.race_position)
	for vehicle: VehicleState in vehicles:
		rows.append({
			"id": vehicle.id,
			"position": vehicle.race_position,
			"archetype": _archetype_of(simulation.config.participants[vehicle.id].stats),
			"finish_tick": vehicle.finish_tick,
			"checkpoints": vehicle.checkpoints_passed,
			"laps": RaceProgress.laps_completed(vehicle, simulation.track),
		})
	return rows


static func _archetype_of(stats: VehicleStats) -> String:
	for name: String in RaceSetup.ARCHETYPES:
		if RaceSetup.archetype(name) == stats:
			return name
	return ""


static func _count(counts: Dictionary[String, int], key: String) -> void:
	counts[key] = counts.get(key, 0) + 1
