class_name BotPowerups
extends RefCounted
## Uso de powerups por ocasión, con el tiempo de reacción de la dificultad.

const MISSILE_MIN: float = 12.0
const MISSILE_MAX: float = 140.0
const MISSILE_MAX_BACK: float = 100.0
## Parte del alcance de la ametralladora a la que un bot la dispara.
const GUN_REACH: float = 0.7
const THREAT_DISTANCE: float = 80.0
## Un misil a esta distancia amenaza aunque apunte a otro.
const STRAY_DISTANCE: float = 24.0
const BEHIND_MIN: float = 4.0
const BEHIND_MAX: float = 40.0
## Giro de la pista en los próximos 80 u que todavía se considera recta.
const STRAIGHT_BEND: float = 0.35
const CANNON_MIN: float = 15.0
const CANNON_MAX: float = 75.0
## Desvío máximo del rumbo al rival para disparar el cañón (6 grados).
const CANNON_CONE: float = 0.105
## En el aire, diferencia máxima con la altura a la que llega el obús.
const CANNON_HEIGHT_GAP: float = 4.0
## Un misil que lo apunta a esta distancia se esquiva con el propulsor de salto.
const JUMP_DISTANCE: float = 40.0
const EMP_AHEAD: int = 2


static func decide(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld = null) -> void:
	var difficulty: BotDifficulty = config.bot_difficulty
	if vehicle.inventory.is_empty() or not vehicle.is_active():
		memory.ready_ticks = -1
		memory.held_ticks = 0
		return
	memory.held_ticks += difficulty.decision_interval_ticks
	var def: PowerupDef = config.powerups[vehicle.inventory[0]]
	memory.aim_back = false
	# El salto sin motivo, solo en recta: en una curva saltaría fuera de la pista.
	var useful: bool = BotArena.is_useful(def, vehicle, memory, state, world) \
			if track.is_arena() else _is_useful(def, vehicle, memory, state, track)
	var wanted: bool = useful or (memory.held_ticks >= difficulty.hoard_ticks
			and (def.kind != PowerupDef.Kind.JUMP_JET or track.is_arena()
					or _on_straight(vehicle, track)))
	if not wanted:
		memory.ready_ticks = -1
		return
	memory.ready_ticks = 0 if memory.ready_ticks < 0 \
			else memory.ready_ticks + difficulty.decision_interval_ticks
	if memory.ready_ticks >= difficulty.reaction_ticks:
		memory.press = true
		memory.ready_ticks = -1
		memory.held_ticks = 0


# Deja memory.aim_back en true si la ocasión está atrás.
static func _is_useful(def: PowerupDef, vehicle: VehicleState, memory: BotMemory,
		state: RaceState, track: TrackDefinition) -> bool:
	match def.kind:
		PowerupDef.Kind.GUIDED_MISSILE:
			var target: int = Missiles.target_for(state, vehicle)
			if target < 0:
				target = Missiles.target_for(state, vehicle, true)
				memory.aim_back = target >= 0
			if target < 0:
				return false
			var gap: float = track.offset_delta(vehicle.track_offset,
					state.vehicles[target].track_offset)
			if memory.aim_back:
				gap = -gap
			return gap > MISSILE_MIN \
					and gap < (MISSILE_MAX_BACK if memory.aim_back else MISSILE_MAX)
		PowerupDef.Kind.CANNON:
			if _in_cone(vehicle, state, def, 1.0):
				return true
			memory.aim_back = _in_cone(vehicle, state, def, -1.0)
			return memory.aim_back
		PowerupDef.Kind.JUMP_JET:
			for missile: MissileState in state.missiles:
				if missile.target_id == vehicle.id \
						and missile.position.distance_to(vehicle.position) < JUMP_DISTANCE:
					return true
		PowerupDef.Kind.EMP:
			var ahead: int = 0
			for other: VehicleState in state.vehicles:
				ahead += int(other.is_active() and other.race_position < vehicle.race_position)
			return ahead >= EMP_AHEAD
		PowerupDef.Kind.AIRSTRIKE:
			for other: VehicleState in Airstrike.targets(state, vehicle):
				if other.race_position < vehicle.race_position:
					return true
		PowerupDef.Kind.ARMOR, PowerupDef.Kind.COUNTERMEASURES:
			return _is_threatened(vehicle, state)
		PowerupDef.Kind.ROCKET_BOOSTER:
			return vehicle.slow_ticks == 0 and _on_straight(vehicle, track)
		PowerupDef.Kind.MACHINE_GUN:
			return not MachineGun.targets_for(state, vehicle, def.homing_distance * GUN_REACH).is_empty()
		PowerupDef.Kind.NAPALM, PowerupDef.Kind.SMOKE_SCREEN, PowerupDef.Kind.MINES:
			for other: VehicleState in state.vehicles:
				if other.id == vehicle.id or not other.is_active():
					continue
				var behind: float = track.offset_delta(other.track_offset, vehicle.track_offset)
				if behind > BEHIND_MIN and behind < BEHIND_MAX:
					return true
	return false


# Mirando a lo largo de un tramo sin curvas.
static func _on_straight(vehicle: VehicleState, track: TrackDefinition) -> bool:
	var now: Vector3 = track.direction_at(vehicle.track_offset)
	return now.angle_to(track.direction_at(vehicle.track_offset + 40.0)) < STRAIGHT_BEND \
			and now.angle_to(track.direction_at(vehicle.track_offset + 80.0)) < STRAIGHT_BEND \
			and (-Basis(vehicle.rotation).z).dot(now) > 0.9


# Un rival a tiro recto; side -1 mira hacia atrás.
static func _in_cone(vehicle: VehicleState, state: RaceState, def: PowerupDef,
		side: float) -> bool:
	var forward: Vector3 = -Basis(vehicle.rotation).z * side
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		var toward: Vector3 = other.position - vehicle.position
		var distance: float = toward.length()
		var aim: Vector3 = forward
		# El auto tira en arco y la explosión alcanza: solo cuenta el ángulo en planta. En el aire
		# el obús tiene que llegar a la altura del rival, con lo que cae en el camino.
		if vehicle.category == VehicleState.Category.GROUND:
			toward.y = 0.0
			aim.y = 0.0
		else:
			var time: float = distance / def.speed
			var reached: float = forward.y * distance \
					- 0.5 * def.gravity_for(vehicle.category) * time * time
			if absf(toward.y - reached) > CANNON_HEIGHT_GAP:
				continue
			toward.y = 0.0
			aim.y = 0.0
		if distance > CANNON_MIN and distance < CANNON_MAX and aim.angle_to(toward) < CANNON_CONE:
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
