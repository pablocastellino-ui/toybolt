class_name Missiles
extends RefCounted
## Misil de corcho: sigue la curva y va directo al objetivo cuando está cerca.

const BODY_RADIUS: float = 0.4
const HIT_DISTANCE: float = 1.7
const LAUNCH_DISTANCE: float = 2.0
const LOOK_AHEAD: float = 5.0
## Diferencia de avance máxima para ir directo: evita apuntar a otro nivel de la pista.
const HOMING_TRACK_GAP: float = 30.0


static func launch(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, powerup: int, events: Array[RaceEvent]) -> void:
	var missile := MissileState.new()
	missile.id = state.next_missile_id
	state.next_missile_id += 1
	missile.owner_id = vehicle.id
	missile.powerup = powerup
	missile.target_id = target_for(state, vehicle)
	var forward: Vector3 = -Basis(vehicle.rotation).z
	missile.direction = forward
	missile.position = vehicle.position
	missile.track_offset = vehicle.track_offset
	missile.hugs_ground = vehicle.category == VehicleState.Category.GROUND
	missile.height = config.tuning_for(vehicle.category).ride_height if missile.hugs_ground \
			else vehicle.position.y - track.point_at(vehicle.track_offset).y
	missile.life_ticks = config.powerups[powerup].duration_ticks
	state.missiles.append(missile)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_LAUNCHED, vehicle.id,
			missile.position, missile.id, missile.target_id, config.powerups[powerup].id))


## Rival inmediato de adelante que sigue en carrera; -1 si no hay.
static func target_for(state: RaceState, vehicle: VehicleState) -> int:
	var best: int = -1
	var best_position: int = 0
	for other: VehicleState in state.vehicles:
		if other.id != vehicle.id and not other.is_finished() \
				and other.race_position < vehicle.race_position \
				and other.race_position > best_position:
			best = other.id
			best_position = other.race_position
	return best


static func step(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, events: Array[RaceEvent]) -> void:
	var index: int = 0
	while index < state.missiles.size():
		var missile: MissileState = state.missiles[index]
		if _advance(state, config, track, world, missile, events):
			index += 1
		else:
			events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_DESTROYED,
					missile.owner_id, missile.position, missile.id, missile.target_id,
					config.powerups[missile.powerup].id))
			state.missiles.remove_at(index)


# Devuelve false cuando el misil desaparece.
static func _advance(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, missile: MissileState, events: Array[RaceEvent]) -> bool:
	var def: PowerupDef = config.powerups[missile.powerup]
	missile.life_ticks -= 1
	if missile.life_ticks < 0:
		return false
	var distance: float = def.speed * SimClock.TICK_DELTA
	var aim: Vector3 = track.point_at(missile.track_offset + LOOK_AHEAD) \
			+ Vector3.UP * missile.height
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
	if to_aim.length_squared() > 0.0001:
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
		if closest.distance_to(vehicle.position) < HIT_DISTANCE:
			Damage.apply_hit(state, track, vehicle, def.damage, missile.owner_id, def.id, events)
			return false
	return true
