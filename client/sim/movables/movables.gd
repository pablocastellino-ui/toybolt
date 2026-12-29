class_name Movables
extends RefCounted
## Obstáculos sueltos como cuerpos rígidos propios (RF-86, especificación 5.4.1).

const GRAVITY: float = 60.0
const MAX_SPEED: float = 110.0
const MAX_SPIN: float = 25.0
const ITERATIONS: int = 6
## Radio envolvente máximo admitido en el catálogo; descarta lejanos sin mirar su tipo.
const MAX_RADIUS: float = 8.0

const SLEEP_SPEED: float = 0.9
const SLEEP_SPIN: float = 0.7
const SLEEP_TICKS: int = 30
## Velocidad de cierre con la que un cuerpo despierta a otro.
const WAKE_SPEED: float = 2.0

const CORRECTION: float = 0.4
const SLOP: float = 0.02

const MOVED_DISTANCE: float = 0.5
const MOVED_ANGLE: float = 0.3
const FALL_DEPTH: float = 40.0
const KILL_Y: float = -15.0
## Alcance en planta en el que un vehículo o un cuerpo puede tocar a otro en un paso.
const NEAR_REACH: float = 20.0
const LOST_TICKS: int = 20 * SimClock.TICK_RATE
const RESET_CLEARANCE: float = 60.0


static func create(spots: Array[MovableSpot]) -> Array[MovableState]:
	var states: Array[MovableState] = []
	for index: int in spots.size():
		var state := MovableState.new()
		state.id = index
		_put_home(state, spots[index])
		states.append(state)
	return states


## Los que ya no están en su lugar, que la grilla de origen no ubica.
static func displaced(states: Array[MovableState]) -> PackedInt32Array:
	var found := PackedInt32Array()
	for state: MovableState in states:
		if state.moved:
			found.append(state.id)
	return found


## Ids, en orden, de los que podrían tocar algo en position: quienes no se movieron están
## donde dice la grilla y los desplazados se miran uno por uno.
static func near_ids(states: Array[MovableState], grid: SpotGrid, away: PackedInt32Array,
		position: Vector3) -> PackedInt32Array:
	var found := PackedInt32Array()
	var reach: float = NEAR_REACH * NEAR_REACH
	var ids: PackedInt32Array = grid.collect(position, NEAR_REACH, PackedInt32Array())
	ids.append_array(away)
	ids.sort()
	# Un desplazado que sigue cerca de su origen aparece dos veces.
	var last: int = -1
	for id: int in ids:
		if id != last and states[id].position.distance_squared_to(position) < reach:
			found.append(id)
		last = id
	return found


static func near(states: Array[MovableState], grid: SpotGrid, away: PackedInt32Array,
		position: Vector3) -> Array[MovableState]:
	var found: Array[MovableState] = []
	for id: int in near_ids(states, grid, away, position):
		found.append(states[id])
	return found


## Avanza un paso. vehicle_positions solo frena la reposición. Con grid se buscan las
## parejas solo entre los cercanos; el resultado es el mismo.
static func step(states: Array[MovableState], spots: Array[MovableSpot], world: SimWorld,
		dt: float, vehicle_positions: PackedVector3Array = PackedVector3Array(),
		grid: SpotGrid = null) -> void:
	var awake: Array[MovableBody] = []
	for state: MovableState in states:
		if not state.sleeping:
			awake.append(MovableBody.new(state, spots[state.id].def))
		elif state.moved:
			state.lost_ticks += 1
			_try_reset(state, spots[state.id], vehicle_positions)
	if awake.is_empty():
		return
	for body: MovableBody in awake:
		_accelerate(body, dt)
	var contacts: Array[MovableContact] = []
	_collect(states, spots, world, awake, contacts, dt, grid)
	for _iteration: int in ITERATIONS:
		for contact: MovableContact in contacts:
			contact.solve()
	var shifts: Dictionary[MovableBody, Vector3] = _corrections(contacts)
	for body: MovableBody in awake:
		_integrate(body, shifts.get(body, Vector3.ZERO), world, dt)
		_settle(body, spots[body.state.id], vehicle_positions)


static func _accelerate(body: MovableBody, dt: float) -> void:
	var state: MovableState = body.state
	state.linear_velocity.y -= GRAVITY * dt
	state.linear_velocity *= maxf(0.0, 1.0 - body.def.linear_damping * dt)
	state.angular_velocity *= maxf(0.0, 1.0 - body.def.angular_damping * dt)


# La cola crece cuando un choque despierta a otro cuerpo.
static func _collect(states: Array[MovableState], spots: Array[MovableSpot], world: SimWorld,
		queue: Array[MovableBody], contacts: Array[MovableContact], dt: float,
		grid: SpotGrid) -> void:
	var everyone := PackedInt32Array(range(states.size())) if grid == null \
			else displaced(states)
	var slots := PackedInt32Array()
	slots.resize(states.size())
	slots.fill(-1)
	for slot: int in queue.size():
		slots[queue[slot].state.id] = slot
	var next: int = 0
	while next < queue.size():
		var a: MovableBody = queue[next]
		MovableContacts.world(a, world, contacts)
		var reach: float = spots[a.state.id].radius
		for j: int in everyone if grid == null \
				else near_ids(states, grid, everyone, a.state.position):
			# Las parejas con cuerpos anteriores de la cola ya se probaron.
			if j == a.state.id or (slots[j] >= 0 and slots[j] < next):
				continue
			var limit: float = reach + spots[j].radius
			if a.state.position.distance_squared_to(states[j].position) > limit * limit:
				continue
			var b: MovableBody = queue[slots[j]] if slots[j] >= 0 \
					else MovableBody.new(states[j], spots[j].def, true)
			var found: Array[Array] = MovableContacts.pair(a, b)
			if slots[j] < 0 and _hits_hard(a, b, found):
				wake(b.state)
				b.release()
				_accelerate(b, dt)
				slots[j] = queue.size()
				queue.append(b)
			for item: Array in found:
				contacts.append(MovableContact.new(a, b, item[0], item[1], item[2]))
		next += 1


static func _hits_hard(a: MovableBody, b: MovableBody, found: Array[Array]) -> bool:
	for item: Array in found:
		var point: Vector3 = item[0]
		var normal: Vector3 = item[1]
		var velocity: Vector3 = a.velocity_at(point - a.state.position) \
				- b.velocity_at(point - b.state.position)
		if velocity.dot(normal) < -WAKE_SPEED:
			return true
	return false


static func wake(state: MovableState) -> void:
	state.sleeping = false
	state.rest_ticks = 0
	state.lost_ticks = 0


# Separa sin añadir velocidad; contactos con la misma normal no se suman.
static func _corrections(
		contacts: Array[MovableContact]) -> Dictionary[MovableBody, Vector3]:
	var shifts: Dictionary[MovableBody, Vector3] = {}
	for contact: MovableContact in contacts:
		if contact.depth <= SLOP:
			continue
		var share: float = 1.0
		var other: MovableBody = contact.b
		if other != null and other.inv_mass > 0.0:
			share = contact.a.inv_mass / (contact.a.inv_mass + other.inv_mass)
			_add_shift(shifts, other, -contact.normal, contact.depth, 1.0 - share)
		_add_shift(shifts, contact.a, contact.normal, contact.depth, share)
	return shifts


static func _add_shift(shifts: Dictionary[MovableBody, Vector3], body: MovableBody,
		normal: Vector3, depth: float, share: float) -> void:
	var shift: Vector3 = shifts.get(body, Vector3.ZERO)
	var need: float = (depth - SLOP) * CORRECTION * share - shift.dot(normal)
	if need > 0.0:
		shifts[body] = shift + normal * need


static func _integrate(body: MovableBody, shift: Vector3, world: SimWorld,
		dt: float) -> void:
	var state: MovableState = body.state
	if body.supported and body.def.rolling_friction > 0.0:
		_resist_rolling(body, dt)
	_limit(state)
	var motion: Vector3 = state.linear_velocity * dt + shift
	_move(state, body.def, motion, world)
	_rotate(body, dt)


static func _limit(state: MovableState) -> void:
	state.linear_velocity = state.linear_velocity.limit_length(MAX_SPEED)
	state.angular_velocity = state.angular_velocity.limit_length(MAX_SPIN)


static func _resist_rolling(body: MovableBody, dt: float) -> void:
	var normal: Vector3 = body.ground
	if body.def.shape == MovableDef.Shape.BOX:
		return
	if body.def.shape == MovableDef.Shape.CYLINDER and absf(body.basis.y.dot(normal)) > 0.3:
		return
	var state: MovableState = body.state
	var along: Vector3 = state.linear_velocity.slide(normal)
	var speed: float = along.length()
	var spin: Vector3 = state.angular_velocity.slide(normal)
	var rim: float = maxf(speed, spin.length() * body.def.size.x * 0.5)
	if rim <= 0.0:
		return
	var lost: float = 1.0 - maxf(0.0, 1.0 - body.def.rolling_friction * dt / rim)
	state.linear_velocity -= along * lost
	state.angular_velocity -= spin * lost


# Un desplazamiento grande podría saltar una pared: se comprueba el del centro.
static func _move(state: MovableState, def: MovableDef, motion: Vector3,
		world: SimWorld) -> void:
	var inner: float = MovableShape.inner_radius(def)
	var length: float = motion.length()
	if length > inner * 0.5:
		var ahead: Vector3 = motion / length * inner
		var hit: SimHit = world.raycast(state.position, state.position + motion + ahead)
		if hit.hit:
			state.position = hit.position + hit.normal * inner
			var into: float = state.linear_velocity.dot(hit.normal)
			if into < 0.0:
				state.linear_velocity -= hit.normal * into * (1.0 + def.restitution)
			return
	state.position += motion


static func _rotate(body: MovableBody, dt: float) -> void:
	var state: MovableState = body.state
	var spin: float = state.angular_velocity.length()
	if spin < 0.00001:
		return
	var inertia: Vector3 = MovableShape.inertia(body.def)
	var before: float = _spin_energy(body.basis, inertia, state.angular_velocity)
	state.rotation = (Quaternion(state.angular_velocity / spin, spin * dt)
			* state.rotation).normalized()
	body.basis = Basis(state.rotation)
	# Al girar el tensor con ω fija la energía podría crecer sola.
	var after: float = _spin_energy(body.basis, inertia, state.angular_velocity)
	if after > before:
		state.angular_velocity *= sqrt(before / after)


static func _spin_energy(basis: Basis, inertia: Vector3, spin: Vector3) -> float:
	var local: Vector3 = spin * basis
	return 0.5 * local.dot(local * inertia)


static func _settle(body: MovableBody, spot: MovableSpot,
		vehicle_positions: PackedVector3Array) -> void:
	var state: MovableState = body.state
	if not state.moved:
		state.moved = _left_home(state, spot)
	if _has_fallen(state, spot):
		state.moved = true
		_sleep(state)
		_try_reset(state, spot, vehicle_positions)
		return
	var slow: bool = state.linear_velocity.length_squared() < SLEEP_SPEED * SLEEP_SPEED \
			and state.angular_velocity.length_squared() < SLEEP_SPIN * SLEEP_SPIN
	if not slow or not body.supported:
		state.rest_ticks = 0
		return
	state.rest_ticks += 1
	# Amortigua la vibración residual del solucionador.
	state.linear_velocity *= 0.9
	state.angular_velocity *= 0.9
	if state.rest_ticks >= SLEEP_TICKS:
		_sleep(state)


static func _sleep(state: MovableState) -> void:
	state.sleeping = true
	state.rest_ticks = 0
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO


static func _left_home(state: MovableState, spot: MovableSpot) -> bool:
	return state.position.distance_squared_to(spot.position) > MOVED_DISTANCE * MOVED_DISTANCE \
			or state.rotation.angle_to(spot.rotation) > MOVED_ANGLE


static func _has_fallen(state: MovableState, spot: MovableSpot) -> bool:
	return state.position.y < spot.position.y - FALL_DEPTH or state.position.y < KILL_Y


static func _try_reset(state: MovableState, spot: MovableSpot,
		vehicle_positions: PackedVector3Array) -> void:
	if state.lost_ticks <= LOST_TICKS and not _has_fallen(state, spot):
		return
	var clearance: float = RESET_CLEARANCE * RESET_CLEARANCE
	for position: Vector3 in vehicle_positions:
		if position.distance_squared_to(spot.position) < clearance \
				or position.distance_squared_to(state.position) < clearance:
			return
	_put_home(state, spot)


static func _put_home(state: MovableState, spot: MovableSpot) -> void:
	state.position = spot.position
	state.rotation = spot.rotation
	state.moved = false
	state.lost_ticks = 0
	_sleep(state)


## Choca un vehículo (sin giro) contra los obstáculos, que sí cambian de estado.
## Llamar antes de step(). El llamador aplica el resultado al vehículo.
static func collide_vehicle(states: Array[MovableState], spots: Array[MovableSpot],
		vehicle: MovableVehicle, world: SimWorld, dt: float) -> MovableImpact:
	var impact := MovableImpact.new()
	if vehicle.radii.is_empty():
		return impact
	var middle: Vector3 = (vehicle.starts[0] + vehicle.ends[0]) * 0.5
	var reach: float = vehicle.motion.length() + MAX_SPEED * dt
	var extent: float = 0.0
	for k: int in vehicle.radii.size():
		extent = maxf(extent, vehicle.radii[k] + maxf(middle.distance_to(vehicle.starts[k]),
				middle.distance_to(vehicle.ends[k])))
	reach += extent
	var far: float = (reach + MAX_RADIUS) * (reach + MAX_RADIUS)
	for state: MovableState in states:
		var away: float = middle.distance_squared_to(state.position)
		if away > far:
			continue
		var spot: MovableSpot = spots[state.id]
		if away <= (reach + spot.radius) * (reach + spot.radius):
			MovableVehicleContact.resolve(state, spot.def, vehicle, world, dt, impact)
	return impact
