class_name MovableVehicleContact
extends RefCounted
## Choque de un vehículo con un obstáculo, con barrido del movimiento relativo.

const SAMPLE_LENGTH: float = 0.4
const MAX_SAMPLES: int = 12
## Por debajo de esta altura un obstáculo no modifica la velocidad vertical.
const SMALL_HEIGHT: float = 1.0
const WAKE_DEPTH: float = 0.05


static func resolve(state: MovableState, def: MovableDef, vehicle: MovableVehicle,
		world: SimWorld, dt: float, impact: MovableImpact) -> void:
	var body := MovableBody.new(state, def)
	var relative: Vector3 = vehicle.motion - state.linear_velocity * dt
	var samples: int = clampi(ceili(relative.length() / SAMPLE_LENGTH), 1, MAX_SAMPLES)
	for sample: int in range(1, samples + 1):
		var remaining: float = 1.0 - float(sample) / samples
		var found: Array = _deepest(body, vehicle, -relative * remaining)
		if found.is_empty():
			continue
		var point: Vector3 = found[0]
		var normal: Vector3 = _push_direction(found[1], vehicle, body.state.position)
		var depth: float = found[2]
		var advance: float = maxf(0.0, relative.dot(normal)) * remaining
		_respond(body, vehicle, point, normal, depth, world, impact)
		_separate(state, def, normal, depth + advance, world, impact)
		return


# Devuelve [punto en el obstáculo, normal hacia afuera del vehículo, penetración].
static func _deepest(body: MovableBody, vehicle: MovableVehicle, offset: Vector3) -> Array:
	var found: Array = []
	var best: float = 0.0
	for k: int in vehicle.radii.size():
		var a: Vector3 = vehicle.starts[k] + offset
		var axis: Vector3 = vehicle.ends[k] + offset - a
		var center: Vector3 = a
		# Proyecciones alternadas: punto más cercano entre el eje y la forma.
		if axis.length_squared() > 0.000001:
			var along: float = 0.5
			for _pass: int in 4:
				var near: Vector3 = MovableContacts.closest_point(body, a + axis * along)
				along = clampf((near - a).dot(axis) / axis.length_squared(), 0.0, 1.0)
			center = a + axis * along
		var local: Vector3 = (center - body.state.position) * body.basis
		var plane: Plane = MovableShape.surface(body.def, local)
		var distance: float = plane.distance_to(local)
		var depth: float = vehicle.radii[k] - distance
		if depth > best:
			best = depth
			var point: Vector3 = body.state.position \
					+ body.basis * (local - plane.normal * distance)
			found = [point, -(body.basis * plane.normal), depth]
	return found


# Nunca hacia abajo: aplastaría el obstáculo contra el piso o levantaría el auto.
static func _push_direction(normal: Vector3, vehicle: MovableVehicle,
		target: Vector3) -> Vector3:
	if normal.y >= 0.0:
		return normal
	var flat := Vector3(normal.x, 0.0, normal.z)
	if flat.length_squared() < 0.01:
		flat = Vector3(vehicle.velocity.x, 0.0, vehicle.velocity.z)
	if flat.length_squared() < 0.01:
		flat = Vector3(target.x - vehicle.starts[0].x, 0.0, target.z - vehicle.starts[0].z)
	return flat.normalized() if flat.length_squared() > 0.000001 else Vector3.RIGHT


static func _respond(body: MovableBody, vehicle: MovableVehicle, point: Vector3,
		normal: Vector3, depth: float, world: SimWorld, impact: MovableImpact) -> void:
	var state: MovableState = body.state
	var arm: Vector3 = point - state.position
	var velocity: Vector3 = vehicle.velocity + impact.velocity_change
	var relative: Vector3 = velocity - body.velocity_at(arm)
	var closing: float = relative.dot(normal)
	if state.sleeping and closing < Movables.WAKE_SPEED * 0.25 and depth < WAKE_DEPTH:
		return
	Movables.wake(state)
	impact.hit = true
	if closing <= 0.0:
		return
	var inv_vehicle: float = 1.0 / vehicle.mass
	var push: float = (1.0 + body.def.restitution) * closing \
			/ (body.compliance(normal, arm) + inv_vehicle)
	var impulse: Vector3 = normal * push
	var slide: Vector3 = relative - normal * closing
	var speed: float = slide.length()
	if speed > 0.001:
		var tangent: Vector3 = slide / speed
		var drag: float = speed / (body.compliance(tangent, arm) + inv_vehicle)
		impulse += tangent * minf(drag, body.def.friction * push)
	impulse.y = maxf(impulse.y, 0.0)
	body.apply(impulse, arm)
	Movables._limit(state)
	var change: Vector3 = -impulse * inv_vehicle
	if body.def.size.y < SMALL_HEIGHT:
		change.y = 0.0
	impact.velocity_change += change
	if closing > impact.closing_speed:
		impact.closing_speed = closing
		impact.point = point
		impact.movable_id = state.id


# Saca al obstáculo del vehículo; lo que la pared no permite lo cede el vehículo.
static func _separate(state: MovableState, def: MovableDef, normal: Vector3,
		distance: float, world: SimWorld, impact: MovableImpact) -> void:
	if state.sleeping:
		return
	var inner: float = MovableShape.inner_radius(def)
	var hit: SimHit = world.raycast(state.position,
			state.position + normal * (distance + inner))
	var free: float = distance
	# El piso bajo un empuje casi horizontal no lo bloquea.
	if hit.hit and hit.normal.dot(normal) < -0.3:
		free = clampf(state.position.distance_to(hit.position) - inner, 0.0, distance)
		impact.position_correction -= normal * (distance - free)
	state.position += normal * free
