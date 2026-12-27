class_name Missiles
extends RefCounted
## Misil de corcho: sigue la curva y va directo al objetivo cuando está cerca.

const BODY_RADIUS: float = 0.4
const HIT_DISTANCE: float = 1.7
const LAUNCH_DISTANCE: float = 2.0
const LOOK_AHEAD: float = 12.0
## Diferencia de avance máxima para ir directo: evita apuntar a otro nivel de la pista.
const HOMING_TRACK_GAP: float = 60.0
## Velocidad con la que un misil aéreo pasa al nivel de su objetivo.
const CLIMB_SPEED: float = 20.0
## Impulso que da a un obstáculo suelto (u/s por unidad de masa).
const MOVABLE_PUSH: float = 12.0


static func launch(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, powerup: int, events: Array[RaceEvent],
		backward: bool = false) -> void:
	var missile := MissileState.new()
	missile.id = state.next_missile_id
	state.next_missile_id += 1
	missile.owner_id = vehicle.id
	missile.powerup = powerup
	missile.target_id = target_for(state, vehicle, backward)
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


static func step(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, events: Array[RaceEvent]) -> void:
	var index: int = 0
	while index < state.missiles.size():
		var missile: MissileState = state.missiles[index]
		if _advance(state, config, track, world, missile, events):
			index += 1
		else:
			# Un disparo de ráfaga se apaga sin aviso.
			if config.powerups[missile.powerup].kind == PowerupDef.Kind.BURST:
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
	Magnet.deflect(state, config, missile, events)
	if def.kind == PowerupDef.Kind.BURST:
		return Burst.advance(state, def, track, world, missile, events)
	if def.kind == PowerupDef.Kind.RUBBER_BAND:
		return RubberBand.advance(state, def, track, world, missile, events)
	missile.life_ticks -= 1
	if missile.life_ticks < 0:
		return false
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
	if world.sweep_sphere(missile.position, motion, BODY_RADIUS).hit:
		return false
	var from: Vector3 = missile.position
	missile.position += motion
	missile.track_offset = track.closest_offset_near(missile.position, missile.track_offset)
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == missile.owner_id or not vehicle.is_active():
			continue
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(
				vehicle.position, from, missile.position)
		if closest.distance_to(vehicle.position) < HIT_DISTANCE * vehicle.size():
			Damage.apply_hit(state, track, vehicle, def.damage, missile.owner_id, def.id, events,
					missile.direction)
			return false
	# El corcho se rompe contra un obstáculo suelto y lo empuja.
	var struck: MovableState = movable_at(state, track, missile)
	if struck == null:
		return true
	push_movable(track, struck, missile)
	return false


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
