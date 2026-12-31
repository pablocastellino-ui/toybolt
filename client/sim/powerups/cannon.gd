class_name Cannon
extends RefCounted
## Cañón (RF-17): obús balístico que sale recto, cae en arco y explota al tocar algo. Es un
## MissileState sin objetivo. La rapidez es constante y lo que cae es el rumbo.

## Altura de la boca sobre el vehículo.
const MUZZLE_HEIGHT: float = 0.5
## Aviones y naves: cuánto puede subir o bajar el tiro hacia un rival que tienen delante, y
## desvío en planta y distancia con los que cuenta como delante.
const ASSIST_PITCH: float = PI / 9.0
const ASSIST_YAW: float = PI / 18.0
const ASSIST_REACH: float = 120.0


static func launch(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		powerup: int, events: Array[RaceEvent], backward: bool) -> void:
	var def: PowerupDef = config.powerups[powerup]
	var shell := MissileState.new()
	shell.id = state.next_missile_id
	state.next_missile_id += 1
	shell.owner_id = vehicle.id
	shell.powerup = powerup
	shell.backward = backward
	shell.hugs_ground = false
	var forward: Vector3 = -Basis(vehicle.rotation).z
	if backward:
		forward = -forward
	# El auto tira con un ángulo fijo sobre la horizontal; el avión y la nave, hacia donde miran.
	if vehicle.category == VehicleState.Category.GROUND:
		var flat: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
		var angle: float = deg_to_rad(def.loft)
		forward = flat * cos(angle) + Vector3.UP * sin(angle)
	else:
		forward = _assisted(state, def, vehicle, forward)
	shell.direction = forward
	shell.position = vehicle.position + Vector3.UP * MUZZLE_HEIGHT
	shell.track_offset = vehicle.track_offset
	shell.life_ticks = def.duration_ticks
	state.missiles.append(shell)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_LAUNCHED, vehicle.id,
			shell.position, shell.id, -1, def.id))


## Ángulo sobre la horizontal con el que el obús de un avión o una nave llega a toward,
## compensando la caída.
static func elevation(def: PowerupDef, category: VehicleState.Category,
		toward: Vector3) -> float:
	var time: float = toward.length() / def.speed
	var drop: float = 0.5 * def.gravity_for(category) * time * time
	return atan2(toward.y - MUZZLE_HEIGHT + drop, Vector2(toward.x, toward.z).length())


# El rumbo en planta es el del vehículo; la altura, la del rival más cercano que tiene delante
# si está dentro del cono vertical. Sin rival, la del cabeceo.
static func _assisted(state: RaceState, def: PowerupDef, vehicle: VehicleState,
		forward: Vector3) -> Vector3:
	var flat := Vector2(forward.x, forward.z).normalized()
	var best: float = ASSIST_REACH
	var result: Vector3 = forward
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		var toward: Vector3 = other.position - vehicle.position
		var distance: float = toward.length()
		if distance >= best or absf(flat.angle_to(Vector2(toward.x, toward.z))) > ASSIST_YAW:
			continue
		var angle: float = elevation(def, vehicle.category, toward)
		if absf(angle) > ASSIST_PITCH:
			continue
		best = distance
		result = Vector3(flat.x * cos(angle), sin(angle), flat.y * cos(angle))
	return result


## Recorrido de un paso, con el rumbo ya caído; el desviado sigue recto. También lo usa el
## cliente para adelantar el obús.
static func fly(shell: MissileState, def: PowerupDef,
		category: VehicleState.Category) -> Vector3:
	var velocity: Vector3 = shell.direction * def.speed
	if not shell.deflected:
		velocity.y -= def.gravity_for(category) * SimClock.TICK_DELTA
		shell.direction = velocity.normalized()
	return shell.direction * def.speed * SimClock.TICK_DELTA


## Avanza el obús. Devuelve false cuando desaparece.
static func advance(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, shell: MissileState, events: Array[RaceEvent]) -> bool:
	shell.life_ticks -= 1
	if shell.life_ticks < 0:
		return false
	var from: Vector3 = shell.position
	var motion: Vector3 = fly(shell, def, state.vehicles[shell.owner_id].category)
	var hit: SimHit = world.sweep_sphere(from, motion, Missiles.BODY_RADIUS,
			SimWorld.SOLID_MASK)
	if hit.hit:
		motion *= hit.fraction
	shell.position += motion
	if not track.is_arena():
		shell.track_offset = track.closest_offset_near(shell.position, shell.track_offset)
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == shell.owner_id or not vehicle.is_active():
			continue
		var closest: Vector3 = Missiles.pass_point(vehicle, from, shell.position)
		if closest.distance_to(vehicle.position) < Missiles.HIT_DISTANCE:
			Damage.apply_hit(state, track, vehicle, def.damage, shell.owner_id, def.id, events,
					shell.direction)
			shell.position = closest
			_explode(state, def, track, world, shell, events, vehicle.id)
			return false
	var struck: MovableState = null if hit.hit else Missiles.movable_at(state, track, shell)
	if struck != null:
		Missiles.push_movable(track, struck, shell)
	elif not hit.hit:
		return true
	_explode(state, def, track, world, shell, events)
	return false


static func _explode(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, shell: MissileState, events: Array[RaceEvent],
		skip_id: int = -1) -> void:
	Damage.explode(state, track, world, shell.position, def.blast_radius, def.blast_damage,
			shell.owner_id, def.id, events, skip_id)
