class_name RubberBand
extends RefCounted
## Banda elástica (RF-17): tiro recto que rebota contra el escenario y los obstáculos. Es un
## MissileState sin objetivo; en los autos va a ras del suelo.

const MIN_AWAY_SQUARED: float = 0.000001


static func launch(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		powerup: int, events: Array[RaceEvent], backward: bool) -> void:
	var def: PowerupDef = config.powerups[powerup]
	var band := MissileState.new()
	band.id = state.next_missile_id
	state.next_missile_id += 1
	band.owner_id = vehicle.id
	band.powerup = powerup
	band.target_id = -1
	band.backward = backward
	band.hugs_ground = vehicle.category == VehicleState.Category.GROUND
	var forward: Vector3 = -Basis(vehicle.rotation).z
	if band.hugs_ground:
		forward = _flat(forward)
		band.height = config.ground_tuning.ride_height
	band.direction = -forward if backward else forward
	band.position = vehicle.position
	band.track_offset = vehicle.track_offset
	band.life_ticks = def.duration_ticks
	band.bounces = def.bounces
	state.missiles.append(band)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_LAUNCHED, vehicle.id,
			band.position, band.id, -1, def.id))


## Avanza el tiro. Devuelve false cuando desaparece.
static func advance(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, band: MissileState, events: Array[RaceEvent]) -> bool:
	band.life_ticks -= 1
	if band.life_ticks < 0:
		return false
	var from: Vector3 = band.position
	var motion: Vector3 = band.direction * def.speed * SimClock.TICK_DELTA
	var hit: SimHit = world.sweep_sphere(from, motion, Missiles.BODY_RADIUS)
	var wall: bool = hit.hit and hit.normal.y <= VehicleMotion.FLOOR_NORMAL_Y
	if wall:
		band.position = from + motion * hit.fraction + hit.normal * VehicleMotion.SKIN
	else:
		if band.hugs_ground:
			# El barrido es horizontal: un muro bajo rebota en vez de treparse.
			var next: Vector3 = from + motion
			var ground: SimHit = world.raycast(next + Vector3.UP * 2.0, next + Vector3.DOWN * 4.0)
			if ground.hit and ground.normal.y > VehicleMotion.FLOOR_NORMAL_Y:
				motion.y = ground.position.y + band.height - from.y
		elif hit.hit:
			# El suelo no es un rebote: se desliza sobre él.
			band.direction = band.direction.slide(hit.normal).normalized()
			motion = motion.slide(hit.normal) + hit.normal * VehicleMotion.SKIN
		band.position = from + motion
	band.track_offset = track.closest_offset_near(band.position, band.track_offset)
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == band.owner_id or not vehicle.is_active():
			continue
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(
				vehicle.position, from, band.position)
		if closest.distance_to(vehicle.position) < Missiles.HIT_DISTANCE * vehicle.size():
			Damage.apply_hit(state, track, vehicle, def.damage, band.owner_id, def.id, events,
					band.direction)
			return false
	if wall:
		return _bounce(state, def, band, hit.normal, events)
	var struck: MovableState = Missiles.movable_at(state, track, band)
	if struck == null:
		return true
	var away: Vector3 = band.position - struck.position
	if band.hugs_ground:
		away.y = 0.0
	# Alejándose, el mismo obstáculo no gasta otro rebote.
	if away.length_squared() < MIN_AWAY_SQUARED or band.direction.dot(away) >= 0.0:
		return true
	Missiles.push_movable(track, struck, band)
	return _bounce(state, def, band, away, events)


# Refleja el tiro; false si ya no le quedan rebotes.
static func _bounce(state: RaceState, def: PowerupDef, band: MissileState, normal: Vector3,
		events: Array[RaceEvent]) -> bool:
	if band.bounces <= 0:
		return false
	if band.hugs_ground:
		normal.y = 0.0
	normal = normal.normalized()
	if normal == Vector3.ZERO:
		return false
	if band.direction.dot(normal) < 0.0:
		band.direction = band.direction.bounce(normal).normalized()
	band.bounces -= 1
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_BOUNCED, band.owner_id,
			band.position, band.id, -1, def.id))
	return true


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z).normalized()
