class_name MovableContacts
extends RefCounted
## Detección de contactos con el escenario y entre obstáculos.

## Hueco dentro del cual ya se considera contacto.
const MARGIN: float = 0.04
const MAX_PER_PAIR: int = 4


static func world(body: MovableBody, sim_world: SimWorld, out: Array[MovableContact]) -> void:
	var center: Vector3 = body.state.position
	if body.def.shape == MovableDef.Shape.SPHERE:
		_sphere_world(body, sim_world, out)
		return
	for arm: Vector3 in MovableShape.extreme_points(body.def, body.basis):
		var point: Vector3 = center + arm
		var hit: SimHit = sim_world.raycast(center, point + arm.normalized() * MARGIN)
		if not hit.hit:
			continue
		var depth: float = (hit.position - point).dot(hit.normal)
		if depth > -MARGIN:
			_add_support(body, point, hit.normal, depth, out)


static func _sphere_world(body: MovableBody, sim_world: SimWorld,
		out: Array[MovableContact]) -> void:
	var radius: float = body.def.size.x * 0.5
	var center: Vector3 = body.state.position
	var hit: SimHit = sim_world.overlap_sphere(center, radius + MARGIN)
	if hit.hit:
		var depth: float = radius - (center - hit.position).dot(hit.normal)
		_add_support(body, center - hit.normal * radius, hit.normal, depth, out)


static func _add_support(body: MovableBody, point: Vector3, normal: Vector3, depth: float,
		out: Array[MovableContact]) -> void:
	out.append(MovableContact.new(body, null, point, normal, depth))
	if normal.y > 0.5:
		body.supported = true
		body.ground = normal


## Hallazgos entre dos cuerpos como [punto, normal hacia a, penetración].
static func pair(a: MovableBody, b: MovableBody) -> Array[Array]:
	var found: Array[Array] = []
	if a.def.shape == MovableDef.Shape.SPHERE:
		_sphere_against(a, b, 1.0, found)
	elif b.def.shape == MovableDef.Shape.SPHERE:
		_sphere_against(b, a, -1.0, found)
	else:
		_points_against(a, b, 1.0, found)
		_points_against(b, a, -1.0, found)
	if found.size() > MAX_PER_PAIR:
		found.sort_custom(func(x: Array, y: Array) -> bool: return x[2] > y[2])
		found.resize(MAX_PER_PAIR)
	return found


static func _sphere_against(ball: MovableBody, other: MovableBody, side: float,
		found: Array[Array]) -> void:
	var radius: float = ball.def.size.x * 0.5
	var local: Vector3 = (ball.state.position - other.state.position) * other.basis
	var plane: Plane = MovableShape.surface(other.def, local)
	var depth: float = radius - plane.distance_to(local)
	if depth <= -MARGIN:
		return
	var normal: Vector3 = other.basis * plane.normal
	found.append([ball.state.position - normal * radius, normal * side, depth])


static func _points_against(from: MovableBody, other: MovableBody, side: float,
		found: Array[Array]) -> void:
	var offset: Vector3 = from.state.position - other.state.position
	var reach: float = MovableShape.bounding_radius(other.def) + MARGIN
	var points: PackedVector3Array = MovableShape.extreme_points(from.def, from.basis)
	# Además de los extremos, el punto de from más cercano a other (caras y costados).
	points.append(_closest_arm(from, other))
	for arm: Vector3 in points:
		var relative: Vector3 = offset + arm
		if relative.length_squared() > reach * reach:
			continue
		var local: Vector3 = relative * other.basis
		var plane: Plane = MovableShape.surface(other.def, local)
		var depth: float = -plane.distance_to(local)
		if depth > -MARGIN:
			found.append([from.state.position + arm, other.basis * plane.normal * side, depth])


static func _closest_arm(from: MovableBody, other: MovableBody) -> Vector3:
	var target: Vector3 = other.state.position
	var point: Vector3 = target
	for _pass: int in 2:
		point = closest_point(from, target)
		target = closest_point(other, point)
	return closest_point(from, target) - from.state.position


static func closest_point(body: MovableBody, to: Vector3) -> Vector3:
	var local: Vector3 = (to - body.state.position) * body.basis
	var plane: Plane = MovableShape.surface(body.def, local)
	return body.state.position + body.basis * (local - plane.normal * plane.distance_to(local))
