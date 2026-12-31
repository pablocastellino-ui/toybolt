class_name Missiles
extends RefCounted
## Misil guiado: sigue la curva y va directo al objetivo cuando está cerca.

const BODY_RADIUS: float = 0.4
const HIT_DISTANCE: float = 1.7
const LAUNCH_DISTANCE: float = 2.0
const LOOK_AHEAD: float = 20.0
## Diferencia de avance máxima para ir directo: evita apuntar a otro nivel de la pista.
const HOMING_TRACK_GAP: float = 60.0
## Velocidad con la que un misil aéreo pasa al nivel de su objetivo.
const CLIMB_SPEED: float = 48.0
## Impulso que da a un obstáculo suelto (u/s por unidad de masa).
const MOVABLE_PUSH: float = 12.0
## Batalla (RF-107): medio cono y alcance en el que elige blanco, y giro máximo (rad/s).
const ARENA_CONE: float = PI / 3.0
const ARENA_REACH: float = 150.0
const ARENA_TURN: float = 6.6
## Ya cerca del blanco cierra más la curva.
const ARENA_NEAR_TURN: float = 14.9
## Altura mínima sobre el piso de un misil aéreo que todavía no está sobre su blanco.
const ARENA_FLOOR: float = 1.5


static func launch(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, powerup: int, events: Array[RaceEvent],
		backward: bool = false) -> void:
	var missile := MissileState.new()
	missile.id = state.next_missile_id
	state.next_missile_id += 1
	missile.owner_id = vehicle.id
	missile.powerup = powerup
	missile.target_id = arena_target(state, vehicle, backward) if track.is_arena() \
			else target_for(state, vehicle, backward)
	missile.backward = backward
	var forward: Vector3 = -Basis(vehicle.rotation).z
	missile.direction = -forward if backward else forward
	missile.position = vehicle.position
	missile.track_offset = vehicle.track_offset
	missile.hugs_ground = vehicle.category == VehicleState.Category.GROUND
	missile.height = config.tuning_for(vehicle.category).ride_height if missile.hugs_ground \
			else vehicle.position.y - track.point_at(vehicle.track_offset).y
	missile.life_ticks = config.powerups[powerup].duration_ticks
	state.missiles.append(missile)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_LAUNCHED, vehicle.id,
			missile.position, missile.id, missile.target_id, config.powerups[powerup].id))


## Rival inmediato de adelante (o de atrás) que sigue en carrera; -1 si no hay.
static func target_for(state: RaceState, vehicle: VehicleState, behind: bool = false) -> int:
	var best: int = -1
	var best_gap: int = 0
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or other.is_finished():
			continue
		var gap: int = other.race_position - vehicle.race_position if behind \
				else vehicle.race_position - other.race_position
		if gap > 0 and (best < 0 or gap < best_gap):
			best = other.id
			best_gap = gap
	return best


## Rival en pie más cercano dentro del cono de adelante (o de atrás); -1 si no hay.
static func arena_target(state: RaceState, vehicle: VehicleState,
		behind: bool = false) -> int:
	var forward: Vector3 = -Basis(vehicle.rotation).z * (-1.0 if behind else 1.0)
	var aim := Vector2(forward.x, forward.z)
	var best: int = -1
	var best_distance: float = ARENA_REACH
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		var toward: Vector3 = other.position - vehicle.position
		var distance: float = toward.length()
		if distance <= best_distance \
				and absf(aim.angle_to(Vector2(toward.x, toward.z))) <= ARENA_CONE:
			best = other.id
			best_distance = distance
	return best


static func step(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, events: Array[RaceEvent]) -> void:
	var index: int = 0
	while index < state.missiles.size():
		var missile: MissileState = state.missiles[index]
		if _advance(state, config, track, world, missile, events):
			index += 1
		else:
			# Un disparo de ametralladora se apaga sin aviso.
			if config.powerups[missile.powerup].kind == PowerupDef.Kind.MACHINE_GUN:
				state.missiles.remove_at(index)
				continue
			events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_DESTROYED,
					missile.owner_id, missile.position, missile.id, missile.target_id,
					config.powerups[missile.powerup].id))
			state.missiles.remove_at(index)


# Devuelve false cuando el misil desaparece.
static func _advance(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, missile: MissileState, events: Array[RaceEvent]) -> bool:
	var def: PowerupDef = config.powerups[missile.powerup]
	Countermeasures.deflect(state, config, missile, events)
	if def.kind == PowerupDef.Kind.MACHINE_GUN:
		return MachineGun.advance(state, def, track, world, missile, events)
	if def.kind == PowerupDef.Kind.CANNON:
		return Cannon.advance(state, def, track, world, missile, events)
	if def.kind == PowerupDef.Kind.AIRSTRIKE:
		return Airstrike.advance(state, def, track, world, missile, events)
	missile.life_ticks -= 1
	if missile.life_ticks < 0:
		return false
	var motion: Vector3 = _arena_motion(state, def, world, missile) if track.is_arena() \
			else _track_motion(state, def, track, world, missile)
	return _travel(state, def, track, world, missile, motion, events)


# Recorrido del paso siguiendo la curva, o directo al objetivo cuando está cerca.
static func _track_motion(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, missile: MissileState) -> Vector3:
	var distance: float = def.speed * SimClock.TICK_DELTA
	if not missile.hugs_ground and missile.target_id >= 0:
		var chased: VehicleState = state.vehicles[missile.target_id]
		if chased.is_active() and absf(track.offset_delta(missile.track_offset,
				chased.track_offset)) < HOMING_TRACK_GAP:
			missile.height = move_toward(missile.height,
					chased.position.y - track.point_at(chased.track_offset).y,
					CLIMB_SPEED * SimClock.TICK_DELTA)
	var ahead: float = -LOOK_AHEAD if missile.backward else LOOK_AHEAD
	var aim: Vector3 = track.point_at(missile.track_offset + ahead) + Vector3.UP * missile.height
	var direct: bool = false
	if missile.target_id >= 0:
		var target: VehicleState = state.vehicles[missile.target_id]
		if target.is_active() \
				and missile.position.distance_to(target.position) < def.homing_distance \
				and absf(track.offset_delta(missile.track_offset,
						target.track_offset)) < HOMING_TRACK_GAP:
			aim = target.position
			direct = true
	var to_aim: Vector3 = aim - missile.position
	# Desviado sigue recto: ni curva ni persecución.
	if not missile.deflected and to_aim.length_squared() > 0.0001:
		missile.direction = to_aim.normalized()
	var motion: Vector3 = missile.direction * distance
	if missile.hugs_ground and not direct:
		var next: Vector3 = missile.position + motion
		var ground: SimHit = world.raycast(next + Vector3.UP * 2.0, next + Vector3.DOWN * 4.0)
		if ground.hit and ground.normal.y > VehicleMotion.FLOOR_NORMAL_Y:
			motion.y = ground.position.y + missile.height - missile.position.y
	return motion


# En la arena persigue directo, girando de a poco; el de un auto va pegado al piso.
static func _arena_motion(state: RaceState, def: PowerupDef, world: SimWorld,
		missile: MissileState) -> Vector3:
	var near: bool = false
	if not missile.deflected and missile.target_id >= 0:
		var target: VehicleState = state.vehicles[missile.target_id]
		if target.is_active():
			var toward: Vector3 = target.position - missile.position
			near = toward.length() < def.homing_distance
			if missile.hugs_ground and not near:
				toward.y = 0.0
				missile.direction.y = 0.0
				missile.direction = missile.direction.normalized()
			if toward.length_squared() > 0.0001:
				missile.direction = _turned(missile.direction, toward.normalized(),
						(ARENA_NEAR_TURN if near else ARENA_TURN) * SimClock.TICK_DELTA)
	var motion: Vector3 = missile.direction * def.speed * SimClock.TICK_DELTA
	if near:
		return motion
	var next: Vector3 = missile.position + motion
	if missile.hugs_ground:
		var ground: SimHit = world.raycast(next + Vector3.UP * 2.0, next + Vector3.DOWN * 4.0)
		if ground.hit and ground.normal.y > VehicleMotion.FLOOR_NORMAL_Y:
			motion.y = ground.position.y + missile.height - missile.position.y
	elif motion.y < 0.0:
		var below: SimHit = world.raycast(next + Vector3.UP, next + Vector3.DOWN * ARENA_FLOOR)
		if below.hit:
			motion.y = below.position.y + ARENA_FLOOR - missile.position.y
	return motion


static func _turned(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	if from.angle_to(to) <= max_angle:
		return to
	var axis: Vector3 = from.cross(to)
	axis = Vector3.UP if axis.length_squared() < 0.000001 else axis.normalized()
	return from.rotated(axis, max_angle).normalized()


# Avanza el recorrido y resuelve contra qué choca. Devuelve false si el misil desaparece.
static func _travel(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, missile: MissileState, motion: Vector3,
		events: Array[RaceEvent]) -> bool:
	if world.sweep_sphere(missile.position, motion, BODY_RADIUS, SimWorld.SOLID_MASK).hit:
		return false
	var from: Vector3 = missile.position
	missile.position += motion
	if not track.is_arena():
		missile.track_offset = track.closest_offset_near(missile.position, missile.track_offset)
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == missile.owner_id or not vehicle.is_active():
			continue
		var closest: Vector3 = pass_point(vehicle, from, missile.position)
		if closest.distance_to(vehicle.position) < HIT_DISTANCE:
			Damage.apply_hit(state, track, vehicle, def.damage, missile.owner_id, def.id, events,
					missile.direction)
			return false
	# El misil se rompe contra un obstáculo suelto y lo empuja.
	var struck: MovableState = movable_at(state, track, missile)
	if struck == null:
		return true
	push_movable(track, struck, missile)
	return false


## Punto del recorrido del proyectil que pasa más cerca del vehículo, contando lo que este
## avanzó en el paso: de frente se cruzan varias unidades por paso.
static func pass_point(vehicle: VehicleState, from: Vector3, to: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(vehicle.position,
			from + vehicle.linear_velocity * SimClock.TICK_DELTA, to)


## El obstáculo suelto que toca el proyectil, o null.
static func movable_at(state: RaceState, track: TrackDefinition,
		missile: MissileState) -> MovableState:
	for movable: MovableState in state.movables:
		var spot: MovableSpot = track.movables[movable.id]
		var reach: float = spot.radius + BODY_RADIUS
		if missile.position.distance_squared_to(movable.position) > reach * reach:
			continue
		var local: Vector3 = (missile.position - movable.position) * Basis(movable.rotation)
		if MovableShape.surface(spot.def, local).distance_to(local) > BODY_RADIUS:
			continue
		return movable
	return null


static func push_movable(track: TrackDefinition, movable: MovableState,
		missile: MissileState) -> void:
	Movables.wake(movable)
	movable.linear_velocity = (movable.linear_velocity + missile.direction
			* (MOVABLE_PUSH / track.movables[movable.id].def.mass)) \
			.limit_length(Movables.MAX_SPEED)
