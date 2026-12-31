class_name BotArena
extends RefCounted
## Bot de batalla: elige una cápsula o un rival, conduce hacia allí esquivando el escenario y
## usa sus powerups por geometría. Genera la misma VehicleInput que un jugador (RF-24).

enum Goal { NONE, CAPSULE, REPAIR, RIVAL, ROAM }

## Integridad por debajo de la cual busca reparación, y hasta qué distancia.
const HURT: int = 40
const REPAIR_SIGHT: float = 250.0
## Con un powerup guardado, solo se desvía por una cápsula a este costo.
const SECOND_CAPSULE: float = 60.0
## Costo por radián de giro hasta una cápsula o un rival.
const CAPSULE_TURN: float = 30.0
const RIVAL_TURN: float = 40.0
## Preferencia por lo que ya perseguía.
const KEEP: float = 25.0
## RF-26: al atacado recientemente se le da menos prioridad.
const RECENT: float = 60.0
## Para que no vayan todos por el mismo.
const VARIETY: int = 80
const CROWD: float = 15.0
## Ventaja por punto de daño que ya tiene el rival.
const WOUNDED: float = 2.5
## Pasos sin acercarse (PROGRESS unidades) antes de cambiar, y pasos que descarta lo dejado.
const GIVE_UP_TICKS: int = 360
const IGNORE_TICKS: int = 480
const PROGRESS: float = 8.0
## Cerca de un rival no cuenta como falta de avance.
const ENGAGED: float = 65.0
## Lo que un auto puede subir sin rampa, y lo que sobra por encima del techo de vuelo.
const CLIMB: float = 3.0
## Abanico de rumbos que se prueban, respecto del deseado (grados).
const FAN: Array[float] = [0.0, 20.0, -20.0, 45.0, -45.0, 80.0, -80.0]
const PROBE_LIFT: float = 0.6
const PROBE_REACH: float = 18.0
const PROBE_PER_SPEED: float = 0.45
## Distancia a los bordes que se respeta al elegir rumbo.
const CAR_EDGE: float = 4.0
const FLYER_EDGE: float = 14.0
const HAZARD_MARGIN: float = 2.0
## Lo que pesa pisar barro o un charco al elegir rumbo: no frena, solo desvía.
const TERRAIN_COST: float = 0.3
## Pasos que se mantiene la altura elegida para pasar sobre algo.
const HEIGHT_HOLD_TICKS: int = 60
## Avanzar menos que esto en BotDriver.BLOCKED_TICKS es estar trabado.
const BLOCKED_DISTANCE: float = 3.0
const ANCHOR_TICKS: int = 600
const ANCHOR_DISTANCE: float = 10.0
const ROAM_MARGIN: float = 80.0
const ROAM_REACHED: float = 45.0
## Alcances para usar cada powerup.
const MISSILE_MIN: float = 8.0
## Distancias de tiro del cañón y error admitido (la explosión alcanza 7 u).
const CANNON_MIN: float = 10.0
const CANNON_MAX: float = 85.0
const CANNON_MISS: float = 4.0
const TRAP_REACH: float = 45.0
const STRIKE_REACH: float = 120.0
const CLOSE_THREAT: float = 20.0
const BOOST_DISTANCE: float = 115.0
const JUMP_DISTANCE: float = 66.0
const DASH_DISTANCE: float = 33.0
## Dentro de este radio y con un giro grande daría vueltas alrededor de la cápsula.
const ORBIT_DISTANCE: float = 40.0


## Conduce cualquier vehículo, como piloto automático. memory guarda las decisiones entre
## pasos: conviene pasar siempre la misma; sin ella decide de nuevo en cada paso.
static func autopilot(vehicle: VehicleState, state: RaceState, config: RaceConfig,
		track: TrackDefinition, world: SimWorld, memory: BotMemory = null) -> VehicleInput:
	var random := RandomNumberGenerator.new()
	random.seed = hash([config.race_seed, vehicle.id])
	if memory == null:
		memory = BotMemory.new()
	if memory.rng_state == 0:
		memory.rng_state = random.state
	return drive(vehicle, memory, state, config, track, world, random)


static func drive(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld,
		random: RandomNumberGenerator) -> VehicleInput:
	var input := VehicleInput.new()
	if not vehicle.is_active():
		return input
	var difficulty: BotDifficulty = config.bot_difficulty
	random.state = memory.rng_state
	if state.tick % difficulty.error_interval_ticks == vehicle.id * 7:
		memory.line_error = random.randf_range(-difficulty.line_error, difficulty.line_error)
	memory.ignored_ticks = maxi(0, memory.ignored_ticks - 1)
	_watch_anchor(vehicle, memory, track, random)
	if (state.tick + vehicle.id) % difficulty.decision_interval_ticks == 0 \
			or memory.goal == Goal.NONE:
		_choose_goal(vehicle, memory, state, config, track, random)
		_choose_course(vehicle, memory, state, config, track, world)
		BotPowerups.decide(vehicle, memory, state, config, track, world)
		_dodge_missile(vehicle, memory, state, config, input)
	_steer(vehicle, memory, input, config.tuning_for(vehicle.category).speed_scale)
	input.use_powerup = memory.press
	input.aim_back = memory.press and memory.aim_back
	memory.press = false
	_recover(vehicle, memory, input, track, random)
	memory.rng_state = random.state
	return input


## Si conviene usar ahora el powerup. Deja memory.aim_back en true si la ocasión está atrás.
static func is_useful(def: PowerupDef, vehicle: VehicleState, memory: BotMemory,
		state: RaceState, world: SimWorld) -> bool:
	match def.kind:
		PowerupDef.Kind.GUIDED_MISSILE:
			for back: bool in [false, true]:
				var target: int = Missiles.arena_target(state, vehicle, back)
				if target >= 0 and _clear_shot(vehicle, state.vehicles[target], world) \
						and vehicle.position.distance_to(state.vehicles[target].position) \
						> MISSILE_MIN:
					memory.aim_back = back
					return true
		PowerupDef.Kind.CANNON:
			for back: bool in [false, true]:
				if _cannon_shot(vehicle, state, def, world, -1.0 if back else 1.0):
					memory.aim_back = back
					return true
		PowerupDef.Kind.MACHINE_GUN:
			for other: VehicleState in MachineGun.targets_for(state, vehicle,
					def.homing_distance * BotPowerups.GUN_REACH):
				if _clear_shot(vehicle, other, world):
					return true
		PowerupDef.Kind.NAPALM, PowerupDef.Kind.SMOKE_SCREEN, PowerupDef.Kind.MINES:
			var forward: Vector3 = -Basis(vehicle.rotation).z
			for other: VehicleState in state.vehicles:
				var toward: Vector3 = other.position - vehicle.position
				if other.id != vehicle.id and other.is_active() and toward.length() < TRAP_REACH \
						and forward.dot(toward) < 0.0:
					return true
		PowerupDef.Kind.EMP:
			return not Emp.targets(state, vehicle, true).is_empty()
		PowerupDef.Kind.AIRSTRIKE:
			for other: VehicleState in Airstrike.targets(state, vehicle, true):
				if other.position.distance_to(vehicle.position) < STRIKE_REACH:
					return true
		PowerupDef.Kind.ARMOR, PowerupDef.Kind.COUNTERMEASURES:
			return BotPowerups._is_threatened(vehicle, state) or (vehicle.integrity <= 50
					and not MachineGun.targets_for(state, vehicle, CLOSE_THREAT).is_empty())
		PowerupDef.Kind.ROCKET_BOOSTER:
			if BotPowerups._is_threatened(vehicle, state):
				return true
			return memory.goal != Goal.RIVAL and memory.clearance >= 1.0 \
					and vehicle.position.distance_to(memory.goal_point) > BOOST_DISTANCE \
					and (-Basis(vehicle.rotation).z).dot(memory.course) > 0.95
		PowerupDef.Kind.JUMP_JET:
			for missile: MissileState in state.missiles:
				if missile.target_id == vehicle.id \
						and missile.position.distance_to(vehicle.position) < JUMP_DISTANCE:
					return true
	return false


# Un rival al que el obús llega si sigue como va: se apunta adonde va a estar.
static func _cannon_shot(vehicle: VehicleState, state: RaceState, def: PowerupDef,
		world: SimWorld, side: float) -> bool:
	var forward: Vector3 = -Basis(vehicle.rotation).z * side
	var aim := Vector2(forward.x, forward.z).normalized()
	var ground: bool = vehicle.category == VehicleState.Category.GROUND
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		var toward: Vector3 = other.position - vehicle.position
		var time: float = toward.length() / def.speed
		toward += other.linear_velocity * time
		var flat := Vector2(toward.x, toward.z)
		var distance: float = flat.length()
		if distance < CANNON_MIN or distance > CANNON_MAX \
				or absf(aim.angle_to(flat)) * distance > CANNON_MISS:
			continue
		# El auto tira con un ángulo fijo: la altura solo depende del terreno. El resto apunta
		# solo dentro de su cono vertical.
		var reachable: bool = absf(toward.y) <= CANNON_MISS if ground \
				else absf(Cannon.elevation(def, vehicle.category, toward)) <= Cannon.ASSIST_PITCH
		if reachable and _clear_shot(vehicle, other, world):
			return true
	return false


static func _clear_shot(vehicle: VehicleState, other: VehicleState, world: SimWorld) -> bool:
	return world == null or not world.raycast(vehicle.position + Vector3.UP * 0.5,
			other.position + Vector3.UP * 0.5).hit


static func _choose_goal(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, random: RandomNumberGenerator) -> void:
	var goal: int = Goal.NONE
	var id: int = -1
	var room: bool = vehicle.inventory.size() < PowerupSystem.INVENTORY_SIZE
	if vehicle.integrity < HURT:
		id = _best_capsule(vehicle, memory, state, config, track,
				CapsuleSpot.Type.REPAIR)
		if id >= 0 and vehicle.position.distance_to(track.capsules[id].position) < REPAIR_SIGHT:
			goal = Goal.REPAIR
	if goal == Goal.NONE:
		var capsule: int = _best_capsule(vehicle, memory, state, config, track,
				CapsuleSpot.Type.POWERUP) if room else -1
		var weapon: PowerupDef = _weapon(vehicle, config)
		var rival: int = -1 if weapon == null else _best_rival(vehicle, memory, state)
		if capsule >= 0 and (vehicle.inventory.is_empty() or rival < 0
				or vehicle.position.distance_to(track.capsules[capsule].position)
				< SECOND_CAPSULE):
			goal = Goal.CAPSULE
			id = capsule
		elif rival >= 0:
			goal = Goal.RIVAL
			id = rival
		else:
			goal = Goal.ROAM
			id = 0
	var point: Vector3 = memory.goal_point
	match goal:
		Goal.CAPSULE, Goal.REPAIR:
			point = track.capsules[id].position
		Goal.RIVAL:
			point = _lead(vehicle, state.vehicles[id], _weapon(vehicle, config))
			point = ArenaBounds.clamp_position(track.arena, point)
		Goal.ROAM:
			if memory.goal != Goal.ROAM or _flat(vehicle.position - point) < ROAM_REACHED:
				point = _roam_point(track, random)
				memory.goal = Goal.NONE
	var distance: float = _flat(point - vehicle.position)
	if goal != memory.goal or id != memory.goal_id:
		memory.goal_best = distance
		memory.goal_ticks = 0
	else:
		memory.goal_ticks += config.bot_difficulty.decision_interval_ticks
		if distance < memory.goal_best - PROGRESS or (goal == Goal.RIVAL and distance < ENGAGED):
			memory.goal_best = minf(distance, memory.goal_best)
			memory.goal_ticks = 0
	memory.goal = goal
	memory.goal_id = id
	memory.goal_point = point
	if memory.goal_ticks >= GIVE_UP_TICKS:
		_abandon(memory, track, random)


# Deja lo que perseguía y sale hacia otro lado.
static func _abandon(memory: BotMemory, track: TrackDefinition,
		random: RandomNumberGenerator) -> void:
	if memory.goal != Goal.ROAM:
		memory.ignored_goal = _key(memory.goal, memory.goal_id)
		memory.ignored_ticks = IGNORE_TICKS
	memory.goal = Goal.ROAM
	memory.goal_id = 0
	memory.goal_point = _roam_point(track, random)
	memory.goal_best = INF
	memory.goal_ticks = 0


static func _key(goal: int, id: int) -> int:
	return goal * 4096 + id


static func _ignored(memory: BotMemory, goal: int, id: int) -> bool:
	return memory.ignored_ticks > 0 and memory.ignored_goal == _key(goal, id)


static func _roam_point(track: TrackDefinition, random: RandomNumberGenerator) -> Vector3:
	var area: Rect2 = track.arena.grow(-ROAM_MARGIN)
	return Vector3(random.randf_range(area.position.x, area.end.x), 0.0,
			random.randf_range(area.position.y, area.end.y))


static func _best_capsule(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, type: CapsuleSpot.Type) -> int:
	var goal: int = Goal.REPAIR if type == CapsuleSpot.Type.REPAIR else Goal.CAPSULE
	var ground: bool = vehicle.category == VehicleState.Category.GROUND
	var air: bool = vehicle.category == VehicleState.Category.AIR
	var forward: Vector3 = -Basis(vehicle.rotation).z
	var best: int = -1
	var best_cost: float = INF
	for index: int in state.capsule_ticks.size():
		if state.capsule_ticks[index] != 0:
			continue
		var spot: CapsuleSpot = track.capsules[index]
		if spot.type != type or (ground and spot.airborne) or (air and not spot.airborne) \
				or _ignored(memory, goal, index):
			continue
		if ground and spot.position.y - vehicle.position.y > CLIMB:
			continue
		if not ground and spot.position.y > config.tuning_for(vehicle.category).max_height + 1.0:
			continue
		var toward: Vector3 = spot.position - vehicle.position
		var distance: float = toward.length()
		if distance - KEEP > best_cost:
			continue
		var angle: float = absf(Vector2(forward.x, forward.z).angle_to(
				Vector2(toward.x, toward.z)))
		var cost: float = distance + angle * CAPSULE_TURN
		# Dentro del radio de giro daría vueltas alrededor.
		if distance < ORBIT_DISTANCE and angle > 1.2:
			cost += SECOND_CAPSULE
		if goal == memory.goal and index == memory.goal_id:
			cost -= KEEP
		if cost < best_cost:
			best_cost = cost
			best = index
	return best


# El primer powerup guardado con el que se puede ir a buscar a alguien; null si no hay.
static func _weapon(vehicle: VehicleState, config: RaceConfig) -> PowerupDef:
	for index: int in vehicle.inventory:
		var def: PowerupDef = config.powerups[index]
		match def.kind:
			PowerupDef.Kind.ARMOR, PowerupDef.Kind.COUNTERMEASURES, PowerupDef.Kind.JUMP_JET, \
					PowerupDef.Kind.ROCKET_BOOSTER:
				continue
		return def
	return null


static func _best_rival(vehicle: VehicleState, memory: BotMemory, state: RaceState) -> int:
	var forward: Vector3 = -Basis(vehicle.rotation).z
	var best: int = -1
	var best_cost: float = INF
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active() \
				or _ignored(memory, Goal.RIVAL, other.id):
			continue
		if vehicle.category == VehicleState.Category.GROUND \
				and other.position.y - vehicle.position.y > CLIMB + 1.0:
			continue
		var toward: Vector3 = other.position - vehicle.position
		var cost: float = toward.length() + RIVAL_TURN * absf(Vector2(forward.x, forward.z)
				.angle_to(Vector2(toward.x, toward.z)))
		cost -= (VehicleState.MAX_INTEGRITY - other.integrity) * WOUNDED
		if other.immunity_ticks > 0:
			cost += RECENT
		cost += posmod(hash([vehicle.id, other.id]), VARIETY)
		for id: int in state.bots:
			if id != vehicle.id and state.bots[id].goal == Goal.RIVAL \
					and state.bots[id].goal_id == other.id and state.vehicles[id].is_active():
				cost += CROWD
		if memory.goal == Goal.RIVAL and memory.goal_id == other.id:
			cost -= KEEP
		if cost < best_cost:
			best_cost = cost
			best = other.id
	return best


# Adonde apuntar: con un proyectil, donde va a estar; con una trampa, más adelante, para
# cruzársele.
static func _lead(vehicle: VehicleState, other: VehicleState, weapon: PowerupDef) -> Vector3:
	var time: float = 0.3
	if weapon != null:
		match weapon.kind:
			PowerupDef.Kind.NAPALM, PowerupDef.Kind.MINES, PowerupDef.Kind.SMOKE_SCREEN:
				time = 1.2
			PowerupDef.Kind.CANNON:
				time = vehicle.position.distance_to(other.position) / weapon.speed
	return other.position + Vector3(other.linear_velocity.x, 0.0, other.linear_velocity.z) * time


# Rumbo libre más parecido al del objetivo y, para quien vuela, la altura.
static func _choose_course(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld) -> void:
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	var flying: bool = vehicle.category != VehicleState.Category.GROUND
	var forward: Vector3 = -Basis(vehicle.rotation).z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var toward: Vector3 = memory.goal_point - vehicle.position
	var desired := Vector3(toward.x, 0.0, toward.z)
	desired = forward if desired.length_squared() < 1.0 else desired.normalized()
	desired = desired.rotated(Vector3.UP, memory.line_error * 0.04)
	var speed: float = Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length()
	var reach: float = PROBE_REACH + speed * PROBE_PER_SPEED
	var height: float = vehicle.position.y + PROBE_LIFT
	if flying:
		memory.height_ticks += config.bot_difficulty.decision_interval_ticks
		if memory.height < 0.0:
			memory.height = vehicle.flight_height
		height = memory.height
		if memory.height_ticks >= HEIGHT_HOLD_TICKS:
			# A la altura del rival o de la cápsula; paseando, a la de salida.
			height = tuning.spawn_height(vehicle.id) if memory.goal == Goal.ROAM \
					else clampf(memory.goal_point.y, tuning.min_height, tuning.max_height)
	# Primero el lado por el que ya venía esquivando.
	var lean: float = 1.0 if memory.course == Vector3.ZERO \
			or desired.signed_angle_to(memory.course, Vector3.UP) >= 0.0 else -1.0
	var best: Vector3 = desired
	var best_score: float = -INF
	var best_free: float = 0.0
	for degrees: float in FAN:
		var turn: float = deg_to_rad(degrees) * lean
		var direction: Vector3 = desired.rotated(Vector3.UP, turn)
		var free: float = _free(vehicle, direction, reach, height, state, config, track, world)
		var dirty: bool = _crosses_terrain(vehicle, direction, reach * free, config, track)
		var score: float = free - absf(turn) * 0.15 - (TERRAIN_COST if dirty else 0.0)
		if score > best_score:
			best_score = score
			best_free = free
			best = direction
		if free >= 1.0 and not dirty:
			break
	var dodged: bool = false
	if flying and best_free < 0.6:
		for other: float in tuning.bot_heights:
			var free: float = _free(vehicle, desired, reach, other, state, config, track, world)
			if free > best_free:
				best_free = free
				best = desired
				height = other
				dodged = true
	# Sin salida hacia ese lado: media vuelta.
	if best_free < 0.15:
		best = -desired if desired.dot(forward) > 0.0 else desired
	# Un avión metido entre un mueble y el borde sale a lo largo del borde, hacia el medio.
	if vehicle.category == VehicleState.Category.AIR and best_free < 0.6 \
			and not track.arena.grow(-FLYER_EDGE).has_point(
					Vector2(vehicle.position.x, vehicle.position.z)):
		var frame: ArenaBounds.Frame = ArenaBounds.frame(track.arena, vehicle.position, 0.0)
		var middle: Vector2 = track.arena.get_center()
		var inward := Vector3(middle.x - vehicle.position.x, 0.0, middle.y - vehicle.position.z)
		best = frame.along * signf(frame.along.dot(inward))
	memory.course = best
	memory.clearance = best_free
	if flying:
		# Solo una altura de esquive se sostiene; la del objetivo se sigue sin demora.
		if dodged:
			memory.height_ticks = 0
		memory.height = height


# Parte del tramo libre de geometría, bordes, trampas, bombas y obstáculos pesados.
static func _free(vehicle: VehicleState, direction: Vector3, reach: float, height: float,
		state: RaceState, config: RaceConfig, track: TrackDefinition, world: SimWorld) -> float:
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	var ground: bool = vehicle.category == VehicleState.Category.GROUND
	var start: Vector3 = vehicle.position
	if ground:
		start.y += PROBE_LIFT
	var motion: Vector3 = direction * reach
	if not ground:
		motion.y = height - start.y
	var free: float = 1.0
	var hit: SimHit = world.sweep_sphere(start, motion, tuning.collision_radius)
	if hit.hit and hit.normal.y < VehicleMotion.FLOOR_NORMAL_Y:
		free = hit.fraction
	var area: Rect2 = track.arena.grow(-(CAR_EDGE if ground else FLYER_EDGE))
	if direction.x > 0.01:
		free = minf(free, maxf(0.0, area.end.x - start.x) / (direction.x * reach))
	elif direction.x < -0.01:
		free = minf(free, maxf(0.0, start.x - area.position.x) / (-direction.x * reach))
	if direction.z > 0.01:
		free = minf(free, maxf(0.0, area.end.y - start.z) / (direction.z * reach))
	elif direction.z < -0.01:
		free = minf(free, maxf(0.0, start.z - area.position.y) / (-direction.z * reach))
	for patch: HazardPatch in state.hazards:
		var def: PowerupDef = config.powerups[patch.powerup]
		# Sus minas no le hacen nada.
		if def.kind == PowerupDef.Kind.MINES and patch.owner_id == vehicle.id:
			continue
		if absf(patch.position.y - vehicle.position.y) < 4.0:
			free = _around(free, start, direction, reach, patch.position,
					def.radius + HAZARD_MARGIN)
	for missile: MissileState in state.missiles:
		var def: PowerupDef = config.powerups[missile.powerup]
		if def.kind == PowerupDef.Kind.AIRSTRIKE and missile.owner_id != vehicle.id:
			free = _around(free, start, direction, reach, missile.position, def.blast_radius)
	for movable: MovableState in state.movables:
		var spot: MovableSpot = track.movables[movable.id]
		if spot.def.mass >= BotSteering.HEAVY_MASS \
				and absf(movable.position.y - vehicle.position.y) < 3.0 + spot.def.size.y * 0.5:
			free = _around(free, start, direction, reach, movable.position,
					spot.radius + HAZARD_MARGIN)
	return clampf(free, 0.0, 1.0)


# Si ese rumbo pasa por terreno que este auto prefiere esquivar.
static func _crosses_terrain(vehicle: VehicleState, direction: Vector3, length: float,
		config: RaceConfig, track: TrackDefinition) -> bool:
	if vehicle.category != VehicleState.Category.GROUND or track.terrain.is_empty():
		return false
	var near: PackedInt32Array = track.terrain_grid().collect(vehicle.position, length + 6.0,
			PackedInt32Array())
	for index: int in near:
		var piece: TerrainPiece = track.terrain[index]
		if absf(piece.position.y - vehicle.position.y) > CLIMB \
				or not BotSteering.dodges_terrain(config.race_seed, vehicle.id, index, piece):
			continue
		if _around(1.0, vehicle.position, direction, maxf(length, 1.0), piece.position,
				piece.reach() + 1.0) < 1.0:
			return true
	return false


# Recorta el tramo libre si pasa a menos de radius (en planta) de un punto que tiene delante.
static func _around(free: float, start: Vector3, direction: Vector3, reach: float,
		point: Vector3, radius: float) -> float:
	var x: float = point.x - start.x
	var z: float = point.z - start.z
	var along: float = x * direction.x + z * direction.z
	if along <= 1.0 or along - radius >= reach * free \
			or absf(x * direction.z - z * direction.x) >= radius:
		return free
	return maxf(0.0, along - radius) / reach


static func _steer(vehicle: VehicleState, memory: BotMemory, input: VehicleInput,
		speed_scale: float) -> void:
	var forward: Vector3 = -Basis(vehicle.rotation).z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var speed: float = Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length()
	# La nave derrapa: se corrige según hacia dónde va.
	if vehicle.category == VehicleState.Category.SPACE and speed > 10.0:
		var motion := Vector3(vehicle.linear_velocity.x, 0.0, vehicle.linear_velocity.z) / speed
		if motion.dot(forward) > 0.5:
			forward = forward.lerp(motion, PathFollower.SHIP_SLIP).normalized()
	var angle: float = 0.0 if memory.course == Vector3.ZERO \
			else forward.signed_angle_to(memory.course, Vector3.UP)
	# La esquiva de la nave ya fijó el volante.
	if not input.drift:
		input.steer = clampf(-angle * 3.0, -1.0, 1.0)
	if (absf(angle) > 1.1 and speed > 28.0 * speed_scale) \
			or (memory.clearance < 0.5 and speed > 30.0 * speed_scale):
		input.brake = 1.0
	else:
		input.throttle = 1.0
	if vehicle.category != VehicleState.Category.GROUND and memory.height >= 0.0:
		input.pitch = PathFollower.climb_input(vehicle, memory.height)


# Con un misil encima: la nave esquiva de costado y quien vuela cambia de altura.
static func _dodge_missile(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, input: VehicleInput) -> void:
	if vehicle.category == VehicleState.Category.GROUND:
		return
	for missile: MissileState in state.missiles:
		if missile.target_id != vehicle.id or missile.owner_id == vehicle.id \
				or missile.position.distance_to(vehicle.position) >= DASH_DISTANCE:
			continue
		if vehicle.category == VehicleState.Category.SPACE and vehicle.dash_ticks == 0 \
				and vehicle.drift_ticks == 0:
			input.drift = true
			input.steer = -1.0 if missile.id % 2 == 0 else 1.0
		elif memory.height_ticks >= HEIGHT_HOLD_TICKS:
			var tuning: VehicleTuning = config.tuning_for(vehicle.category)
			memory.height = tuning.spawn_heights[0] if memory.height > tuning.spawn_heights[0] \
					else tuning.spawn_heights[-1]
			memory.height_ticks = 0


# Trabado contra algo: retrocede; si se repite, se va hacia otro lado.
static func _recover(vehicle: VehicleState, memory: BotMemory, input: VehicleInput,
		track: TrackDefinition, random: RandomNumberGenerator) -> void:
	if vehicle.category == VehicleState.Category.AIR:
		return
	if memory.reverse_ticks > 0:
		memory.reverse_ticks -= 1
		input.throttle = 0.0
		input.brake = 1.0
		input.steer = -input.steer
		return
	# Por lo que avanzó: encajado entre dos paredes la velocidad no baja.
	memory.slow_ticks += 1
	if memory.slow_ticks < BotDriver.BLOCKED_TICKS:
		return
	memory.slow_ticks = 0
	var moved: float = vehicle.position.distance_to(memory.blocked_at)
	memory.blocked_at = vehicle.position
	if moved >= BLOCKED_DISTANCE:
		return
	memory.reverse_ticks = BotDriver.REVERSE_TICKS
	memory.tries += 1
	if memory.tries >= 2:
		# Cada intento de más retrocede un poco distinto.
		memory.reverse_ticks += random.randi_range(0, BotDriver.REVERSE_TICKS)
		_abandon(memory, track, random)


# Dando vueltas en el mismo lugar: otro objetivo.
static func _watch_anchor(vehicle: VehicleState, memory: BotMemory, track: TrackDefinition,
		random: RandomNumberGenerator) -> void:
	memory.anchor_ticks += 1
	if memory.anchor_ticks < ANCHOR_TICKS:
		return
	if vehicle.position.distance_to(memory.anchor) < ANCHOR_DISTANCE:
		_abandon(memory, track, random)
	else:
		memory.tries = 0
	memory.anchor = vehicle.position
	memory.anchor_ticks = 0


static func _flat(vector: Vector3) -> float:
	return Vector2(vector.x, vector.z).length()
