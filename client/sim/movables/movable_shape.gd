class_name MovableShape
extends RefCounted
## Geometría de las tres formas, en coordenadas locales salvo que se indique.


static func bounding_radius(def: MovableDef) -> float:
	match def.shape:
		MovableDef.Shape.SPHERE:
			return def.size.x * 0.5
		MovableDef.Shape.CYLINDER:
			return Vector2(def.size.x, def.size.y).length() * 0.5
	return def.size.length() * 0.5


static func inner_radius(def: MovableDef) -> float:
	match def.shape:
		MovableDef.Shape.SPHERE:
			return def.size.x * 0.5
		MovableDef.Shape.CYLINDER:
			return minf(def.size.x, def.size.y) * 0.5
	return minf(def.size.x, minf(def.size.y, def.size.z)) * 0.5


## Diagonal del tensor de inercia.
static func inertia(def: MovableDef) -> Vector3:
	var s: Vector3 = def.size
	match def.shape:
		MovableDef.Shape.SPHERE:
			return Vector3.ONE * (0.1 * def.mass * s.x * s.x)
		MovableDef.Shape.CYLINDER:
			var side: float = def.mass * (0.75 * s.x * s.x + s.y * s.y) / 12.0
			return Vector3(side, def.mass * s.x * s.x * 0.125, side)
	return Vector3(s.y * s.y + s.z * s.z, s.x * s.x + s.z * s.z,
			s.x * s.x + s.y * s.y) * (def.mass / 12.0)


## Plano tangente a la superficie más cercana a p: distance_to(p) es la distancia
## con signo (negativa dentro).
static func surface(def: MovableDef, p: Vector3) -> Plane:
	match def.shape:
		MovableDef.Shape.SPHERE:
			var out: Vector3 = p.normalized() if p.length_squared() > 0.000001 else Vector3.UP
			return Plane(out, out * (def.size.x * 0.5))
		MovableDef.Shape.CYLINDER:
			return _cylinder_surface(def.size.x * 0.5, def.size.y * 0.5, p)
	return _box_surface(def.size * 0.5, p)


static func _box_surface(half: Vector3, p: Vector3) -> Plane:
	var near: Vector3 = p.clamp(-half, half)
	var away: Vector3 = p - near
	if away.length_squared() > 0.000001:
		return Plane(away.normalized(), near)
	var room: Vector3 = half - p.abs()
	var axis: int = room.min_axis_index()
	var normal := Vector3.ZERO
	normal[axis] = 1.0 if p[axis] >= 0.0 else -1.0
	near[axis] = half[axis] * normal[axis]
	return Plane(normal, near)


static func _cylinder_surface(radius: float, half: float, p: Vector3) -> Plane:
	var radial := Vector3(p.x, 0.0, p.z)
	var length: float = radial.length()
	var out: Vector3 = radial / length if length > 0.000001 else Vector3.RIGHT
	var cap: float = 1.0 if p.y >= 0.0 else -1.0
	var near: Vector3 = out * minf(length, radius) + Vector3(0, clampf(p.y, -half, half), 0)
	var away: Vector3 = p - near
	if away.length_squared() > 0.000001:
		return Plane(away.normalized(), near)
	if radius - length < half - absf(p.y):
		return Plane(out, out * radius + Vector3(0, p.y, 0))
	return Plane(Vector3(0, cap, 0), Vector3(p.x, half * cap, p.z))


## Puntos extremos, relativos al centro y en coordenadas del mundo. En el
## cilindro, los de cada borde se eligen según hacia dónde queda "abajo".
static func extreme_points(def: MovableDef, basis: Basis) -> PackedVector3Array:
	var points := PackedVector3Array()
	var half: Vector3 = def.size * 0.5
	if def.shape == MovableDef.Shape.BOX:
		var x: Vector3 = basis.x * half.x
		var y: Vector3 = basis.y * half.y
		var z: Vector3 = basis.z * half.z
		for end: Vector3 in [-y, y]:
			points.append_array(PackedVector3Array([
					end - x - z, end + x - z, end - x + z, end + x + z]))
	elif def.shape == MovableDef.Shape.CYLINDER:
		var axis: Vector3 = basis.y
		var down: Vector3 = Vector3.DOWN + axis * axis.y
		down = down.normalized() if down.length_squared() > 0.0001 else basis.x
		var low: Vector3 = down * half.x
		var side: Vector3 = axis.cross(down) * half.x
		for end: Vector3 in [-axis * half.y, axis * half.y]:
			points.append_array(PackedVector3Array([
					end + low, end + side, end - side, end - low]))
	return points
