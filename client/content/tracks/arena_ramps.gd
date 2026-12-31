extends RefCounted
## Rampas de las arenas (RF-102): cuñas macizas del piso a la tapa de un mueble. Cada una es
## {"from": [x, altura, z], "to": [x, altura, z], "half": media anchura}; "from" es el pie y
## "to" el borde de arriba, al ras del mueble. El horneado dibuja la misma cuña.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

## Pendiente máxima: 17 grados.
const MAX_SLOPE: float = 0.3058
## El piso y las tapas chocan apenas por debajo de su altura nominal.
const SURFACE_GAP: float = 0.03
## Largo de cada paño visible.
const PIECE: float = 9.0


## Esquinas: pie izquierdo y derecho, tope izquierdo y derecho, y bajo el tope.
static func corners(ramp: Dictionary) -> PackedVector3Array:
	var from: Vector3 = point(ramp["from"]) + Vector3.DOWN * SURFACE_GAP
	var to: Vector3 = point(ramp["to"]) + Vector3.DOWN * SURFACE_GAP
	var side: Vector3 = Vector3(to.x - from.x, 0.0, to.z - from.z).normalized() \
			.cross(Vector3.UP) * float(ramp["half"])
	var under := Vector3(to.x, from.y, to.z)
	return PackedVector3Array([from - side, from + side, to - side, to + side,
			under - side, under + side])


static func point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


static func add_collision(builder: TrackBuilder, ramps: Array) -> void:
	for ramp: Dictionary in ramps:
		var body: StaticBody3D = builder._add_body_node(TrackBuilder.RAMP)
		var shape := ConvexPolygonShape3D.new()
		shape.points = corners(ramp)
		builder._add_shape(body, shape)


## Si el punto, en planta, queda a menos de margin de la rampa.
static func covers(ramp: Dictionary, spot: Vector3, margin: float = 0.0) -> bool:
	var from := Vector2(ramp["from"][0], ramp["from"][2])
	var along: Vector2 = Vector2(ramp["to"][0], ramp["to"][2]) - from
	var length: float = along.length()
	along /= length
	var offset: Vector2 = Vector2(spot.x, spot.z) - from
	var forward: float = offset.dot(along)
	return forward > -margin and forward < length + margin \
			and absf(offset.dot(along.orthogonal())) < float(ramp["half"]) + margin


static func any_covers(ramps: Array, spot: Vector3, margin: float = 0.0) -> bool:
	return ramps.any(func(ramp: Dictionary) -> bool: return covers(ramp, spot, margin))


## Caras visibles de una rampa: {"points": 4 esquinas en sentido horario vistas de frente,
## "uv": en unidades, "top": si es el paño de rodar, "piece": número de paño}.
static func faces(ramp: Dictionary) -> Array[Dictionary]:
	var c: PackedVector3Array = corners(ramp)
	var length: float = c[0].distance_to(c[2])
	var width: float = float(ramp["half"]) * 2.0
	var count: int = maxi(1, ceili(length / PIECE))
	var result: Array[Dictionary] = []
	var right: Vector3 = (c[1] - c[0]).normalized()
	for index: int in count:
		var near: float = float(index) / count
		var far: float = float(index + 1) / count
		result.append(_face([c[0].lerp(c[2], near), c[0].lerp(c[2], far),
				c[1].lerp(c[3], far), c[1].lerp(c[3], near)], Vector3.UP,
				[Vector2(near * length, 0.0), Vector2(far * length, 0.0),
				Vector2(far * length, width), Vector2(near * length, width)], true, index))
		# Costados cerrados hasta el piso.
		for side: int in 2:
			var low_near: Vector3 = c[side].lerp(c[4 + side], near)
			var low_far: Vector3 = c[side].lerp(c[4 + side], far)
			var high_near: Vector3 = c[side].lerp(c[2 + side], near)
			var high_far: Vector3 = c[side].lerp(c[2 + side], far)
			result.append(_face([low_near, low_far, high_far, high_near],
					right * (1.0 if side == 1 else -1.0), [Vector2(near * length, 0.0),
					Vector2(far * length, 0.0), Vector2(far * length, high_far.y - low_far.y),
					Vector2(near * length, high_near.y - low_near.y)], false, index))
	var back: Vector3 = c[2] - c[0]
	back.y = 0.0
	result.append(_face([c[4], c[5], c[3], c[2]], back.normalized(), [Vector2.ZERO,
			Vector2(width, 0.0), Vector2(width, c[2].y - c[4].y),
			Vector2(0.0, c[2].y - c[4].y)], false, 0))
	return result


# Ordena las esquinas para que la cara mire hacia outward. Las tres primeras nunca quedan
# alineadas: en el pie, el costado es un triángulo.
static func _face(points: Array, outward: Vector3, uv: Array, top: bool,
		piece: int) -> Dictionary:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	if a.distance_squared_to(b) < 0.0001 or (c - a).cross(b - a).length() < 0.0001:
		points = [points[0], points[2], points[3], points[3]]
		uv = [uv[0], uv[2], uv[3], uv[3]]
		a = points[0]
		b = points[1]
		c = points[2]
	if (c - a).cross(b - a).dot(outward) < 0.0:
		points = [points[0], points[3], points[2], points[1]]
		uv = [uv[0], uv[3], uv[2], uv[1]]
	var typed: Array[Vector3] = []
	typed.assign(points)
	var typed_uv: Array[Vector2] = []
	typed_uv.assign(uv)
	return {"points": typed, "uv": typed_uv, "top": top, "piece": piece}
