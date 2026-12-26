class_name Damage
extends RefCounted
## Punto único de entrada de los impactos (RF-19).

const IMMUNITY_TICKS: int = 120
const HIT_SPEED_FACTOR: float = 0.5


## La burbuja se gasta y devuelve true si absorbe el efecto.
static func absorb(state: RaceState, vehicle: VehicleState, source_id: int,
		powerup: StringName, events: Array[RaceEvent]) -> bool:
	if vehicle.bubble_ticks <= 0:
		return false
	vehicle.bubble_ticks = 0
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT_ABSORBED, vehicle.id,
			vehicle.position, 0, source_id, powerup))
	return true


static func apply_hit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, source_id: int, powerup: StringName, events: Array[RaceEvent]) -> void:
	if not vehicle.is_active() or vehicle.immunity_ticks > 0:
		return
	if absorb(state, vehicle, source_id, powerup, events):
		return
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	vehicle.immunity_ticks = IMMUNITY_TICKS
	vehicle.linear_velocity *= HIT_SPEED_FACTOR
	vehicle.cruise_speed *= HIT_SPEED_FACTOR
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
			vehicle.position, damage, source_id, powerup))
	if vehicle.integrity == 0:
		Respawn.begin(vehicle, VehicleState.RespawnCause.WRECK, track)
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id,
				vehicle.position, 0, source_id, powerup))
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RESPAWN_STARTED, vehicle.id,
				vehicle.position, VehicleState.RespawnCause.WRECK))
