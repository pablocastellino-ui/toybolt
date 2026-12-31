class_name Airstrike
extends RefCounted
## Bombardeo: mientras dura strike_ticks caen bombas sobre los blancos. Las bombas son
## MissileState sin objetivo que bajan en vertical. Las crea solo la carrera: la predicción del
## cliente no, porque dependen del puesto de los rivales y del azar.

const MAX_TARGETS: int = 3
## Altura de caída y, si hay un techo más alto que MIN_CEILING, distancia bajo él.
const HEIGHT: float = 40.0
const MIN_CEILING: float = 25.0
const CEILING_GAP: float = 1.0
## Dispersión alrededor del blanco.
const SCATTER: float = 4.0
## Parte del tiempo de caída con la que se adelanta al blanco.
const LEAD: float = 0.8
const BOMB_LIFE: int = 120
const BODY_RADIUS: float = 0.5


## Blancos en carrera: hasta MAX_TARGETS rivales inmediatos de adelante en puesto; si no hay,
## los de atrás.
## En batalla son los MAX_TARGETS en pie más cercanos.
static func targets(state: RaceState, user: VehicleState,
		battle: bool = false) -> Array[VehicleState]:
	if battle:
		var close: Array[VehicleState] = []
		for other: VehicleState in state.vehicles:
			if other.id != user.id and other.is_active():
				close.append(other)
		close.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
			var first: float = a.position.distance_squared_to(user.position)
			var second: float = b.position.distance_squared_to(user.position)
			return first < second if first != second else a.id < b.id)
		return close.slice(0, MAX_TARGETS)
	var ahead: Array[VehicleState] = []
	var behind: Array[VehicleState] = []
	for other: VehicleState in state.vehicles:
		if other.id == user.id or not other.is_active():
			continue
		if other.race_position < user.race_position:
			ahead.append(other)
		else:
			behind.append(other)
	var found: Array[VehicleState] = behind if ahead.is_empty() else ahead
	found.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		var first: int = absi(a.race_position - user.race_position)
		var second: int = absi(b.race_position - user.race_position)
		return first < second if first != second else a.id < b.id)
	return found.slice(0, MAX_TARGETS)


## Suelta la bomba que toque en este paso de cada bombardeo en curso.
static func step(state: RaceState, config: RaceConfig, world: SimWorld,
		random: RandomNumberGenerator, events: Array[RaceEvent]) -> void:
	var index: int = config.powerup_of(PowerupDef.Kind.AIRSTRIKE)
	if index < 0:
		return
	var def: PowerupDef = config.powerups[index]
	for user: VehicleState in state.vehicles:
		if user.strike_ticks <= 0 or not user.is_active():
			continue
		var elapsed: int = def.duration_ticks - user.strike_ticks
		if elapsed % def.emit_interval != 0 or state.missiles.size() >= MachineGun.MAX_LIVE:
			continue
		var found: Array[VehicleState] = targets(state, user, config.is_battle())
		if found.is_empty():
			continue
		var turn: int = floori(float(elapsed) / def.emit_interval)
		_drop(state, def, index, world, random, user, found[turn % found.size()], events)


static func _drop(state: RaceState, def: PowerupDef, powerup: int, world: SimWorld,
		random: RandomNumberGenerator, user: VehicleState, target: VehicleState,
		events: Array[RaceEvent]) -> void:
	var lead: float = HEIGHT / def.speed * LEAD
	var point: Vector3 = target.position + Vector3(
			target.linear_velocity.x * lead + random.randf_range(-SCATTER, SCATTER), 0.0,
			target.linear_velocity.z * lead + random.randf_range(-SCATTER, SCATTER))
	var height: float = HEIGHT
	# Un techo alto baja el punto de partida; uno cercano no: la bomba explota contra él.
	var roof: SimHit = world.raycast(point + Vector3.UP * 0.5, point + Vector3.UP * HEIGHT)
	if roof.hit and roof.position.y - point.y > MIN_CEILING:
		height = roof.position.y - point.y - CEILING_GAP
	var bomb := MissileState.new()
	bomb.id = state.next_missile_id
	state.next_missile_id += 1
	bomb.owner_id = user.id
	bomb.powerup = powerup
	bomb.direction = Vector3.DOWN
	bomb.position = point + Vector3.UP * height
	bomb.track_offset = target.track_offset
	bomb.hugs_ground = false
	bomb.life_ticks = BOMB_LIFE
	state.missiles.append(bomb)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_LAUNCHED, user.id,
			bomb.position, bomb.id, -1, def.id))


## Avanza una bomba. Devuelve false cuando desaparece.
static func advance(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, bomb: MissileState, events: Array[RaceEvent]) -> bool:
	bomb.life_ticks -= 1
	if bomb.life_ticks < 0:
		return false
	var from: Vector3 = bomb.position
	var motion: Vector3 = bomb.direction * def.speed * SimClock.TICK_DELTA
	var hit: SimHit = world.sweep_sphere(from, motion, BODY_RADIUS)
	if hit.hit:
		motion *= hit.fraction
	bomb.position += motion
	var touched: bool = hit.hit or Missiles.movable_at(state, track, bomb) != null
	for vehicle: VehicleState in state.vehicles:
		if touched:
			break
		if vehicle.id == bomb.owner_id or not vehicle.is_active():
			continue
		touched = Geometry3D.get_closest_point_to_segment(vehicle.position, from, bomb.position) \
				.distance_to(vehicle.position) < Missiles.HIT_DISTANCE
	if not touched:
		return true
	Damage.explode(state, track, world, bomb.position, def.blast_radius, def.blast_damage,
			bomb.owner_id, def.id, events)
	return false
