class_name BotPowerups
extends RefCounted
## Uso de powerups por ocasión, con el tiempo de reacción de la dificultad.

const MISSILE_MIN: float = 12.0
const MISSILE_MAX: float = 140.0
## Parte del alcance de la ráfaga a la que un bot la dispara.
const BURST_REACH: float = 0.7
const THREAT_DISTANCE: float = 80.0
## Un misil a esta distancia amenaza aunque apunte a otro.
const STRAY_DISTANCE: float = 24.0
const BEHIND_MIN: float = 4.0
const BEHIND_MAX: float = 40.0
## Giro de la pista en los próximos 80 u que todavía se considera recta.
const STRAIGHT_BEND: float = 0.35


static func decide(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition) -> void:
	var difficulty: BotDifficulty = config.bot_difficulty
	if vehicle.inventory.is_empty() or not vehicle.is_active():
		memory.ready_ticks = -1
		memory.held_ticks = 0
		return
	memory.held_ticks += difficulty.decision_interval_ticks
	var def: PowerupDef = config.powerups[vehicle.inventory[0]]
	var wanted: bool = _is_useful(def, vehicle, state, track) \
			or memory.held_ticks >= difficulty.hoard_ticks
	if not wanted:
		memory.ready_ticks = -1
		return
	memory.ready_ticks = 0 if memory.ready_ticks < 0 \
			else memory.ready_ticks + difficulty.decision_interval_ticks
	if memory.ready_ticks >= difficulty.reaction_ticks:
		memory.press = true
		memory.ready_ticks = -1
		memory.held_ticks = 0


static func _is_useful(def: PowerupDef, vehicle: VehicleState, state: RaceState,
		track: TrackDefinition) -> bool:
	match def.kind:
		PowerupDef.Kind.CORK_MISSILE:
			var target: int = Missiles.target_for(state, vehicle)
			if target < 0:
				return false
			var gap: float = track.offset_delta(vehicle.track_offset,
					state.vehicles[target].track_offset)
			return gap > MISSILE_MIN and gap < MISSILE_MAX
		PowerupDef.Kind.BUBBLE:
			return _is_threatened(vehicle, state)
		PowerupDef.Kind.TURBO_CELL:
			var now: Vector3 = track.direction_at(vehicle.track_offset)
			return vehicle.slow_ticks == 0 \
					and now.angle_to(track.direction_at(vehicle.track_offset + 40.0)) \
							< STRAIGHT_BEND \
					and now.angle_to(track.direction_at(vehicle.track_offset + 80.0)) \
							< STRAIGHT_BEND \
					and (-Basis(vehicle.rotation).z).dot(now) > 0.9
		PowerupDef.Kind.BURST:
			return not Burst.targets_for(state, vehicle, def.homing_distance * BURST_REACH).is_empty()
		PowerupDef.Kind.GLUE, PowerupDef.Kind.SMOKE_TRAIL:
			for other: VehicleState in state.vehicles:
				if other.id == vehicle.id or not other.is_active():
					continue
				var behind: float = track.offset_delta(other.track_offset, vehicle.track_offset)
				if behind > BEHIND_MIN and behind < BEHIND_MAX:
					return true
	return false


# Un misil que lo apunta, o uno cercano que se le acerca.
static func _is_threatened(vehicle: VehicleState, state: RaceState) -> bool:
	for missile: MissileState in state.missiles:
		if missile.owner_id == vehicle.id:
			continue
		var distance: float = missile.position.distance_to(vehicle.position)
		if distance < THREAT_DISTANCE and (missile.target_id == vehicle.id or distance < STRAY_DISTANCE):
			return true
	return false
