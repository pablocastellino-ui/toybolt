extends RefCounted
## Recorrido de la Cocina: planta de rectas y arcos de radio conocido, y perfil de altura
## separado, para que las pendientes no tengan sobresaltos.

## Vértices en orden de carrera: x, altura, z y radio de la curva (0: sin curva, solo fija la
## altura). La altura se alcanza en la mitad de la curva. La salida es el primero, sobre el
## piso y bajo la mesa, mirando a +X.
const VERTICES: Array[Vector4] = [
	# Salida y recta de turbo bajo la mesa.
	Vector4(-140, 0, 175, 0), Vector4(20, 0, 175, 0),
	# Serpentina del piso, al este.
	Vector4(216, 0, 175, 42), Vector4(216, 0, 91, 42), Vector4(100, 0, 91, 42),
	Vector4(100, 0, 7, 42), Vector4(216, 0, 7, 42), Vector4(216, 0, -78, 42),
	# Chicana hacia el oeste y U por debajo de la mesa.
	Vector4(142, 0, -78, 64), Vector4(90, 0, -30, 42), Vector4(46, 0, -68, 50),
	Vector4(1, 0, -68, 64), Vector4(-42, 0, -30, 42), Vector4(-100, 0, -30, 42),
	Vector4(-100, 0, 134, 44), Vector4(-188, 0, 134, 44), Vector4(-188, 0, -30, 42),
	Vector4(-272, 0, -30, 42), Vector4(-272, 0, -118, 44),
	# Subida sobre libros y entrada a la mesa por encima de la chicana.
	Vector4(-226, 0, -118, 0), Vector4(-90, 30, -118, 64), Vector4(-90, 30, 55, 64),
	# Mesa puesta: tres pasadas.
	Vector4(80, 30, 55, 42), Vector4(80, 30, 139, 42), Vector4(0, 30, 139, 59),
	Vector4(-35, 30, 100, 59), Vector4(-95, 30, 100, 59), Vector4(-130, 30, 139, 59),
	Vector4(-254, 30, 139, 42), Vector4(-254, 30, 223, 42), Vector4(90, 30, 223, 64),
	# Puente a la mesada y lado este.
	Vector4(268, 36, 105, 70), Vector4(314, 36, 50, 48), Vector4(250, 36, 6, 46),
	Vector4(250, 36, -40, 47), Vector4(314, 36, -95, 64), Vector4(314, 36, -190, 64),
	# Lado norte: recta larga, chicanas y curvas enlazadas.
	Vector4(96, 36, -190, 55), Vector4(60, 36, -154, 42), Vector4(20, 36, -154, 42),
	Vector4(-19, 36, -198, 42), Vector4(-56, 36, -198, 42), Vector4(-106, 36, -156, 42),
	Vector4(-160, 36, -206, 50), Vector4(-208, 36, -182, 50), Vector4(-240, 36, -182, 0),
	# Bajada de cartón por el oeste.
	Vector4(-316, 33, -182, 64), Vector4(-316, 24, -90, 64), Vector4(-298, 18, -35, 64),
	Vector4(-298, 11, 40, 64), Vector4(-316, 4, 100, 64), Vector4(-316, 0, 175, 64),
	Vector4(-245, 0, 175, 0),
]

## Separación de los puntos de la curva final, en unidades de la planta.
const COARSE: float = 3.0
## Media ventana, en muestras de COARSE, con la que se redondean los cambios de pendiente.
const SMOOTH: int = 7


static func create() -> Curve3D:
	var plan := PackedVector2Array()
	# Índice en plan de la mitad de cada curva.
	var middles := PackedInt32Array()
	middles.resize(VERTICES.size())
	var count: int = VERTICES.size()
	var cursor := _flat(0)
	for step: int in range(1, count + 1):
		var index: int = step % count
		var vertex: Vector2 = _flat(index)
		var into: Vector2 = (vertex - _flat(index - 1)).normalized()
		var out: Vector2 = (_flat(index + 1) - vertex).normalized()
		var turn: float = into.angle_to(out)
		var radius: float = VERTICES[index].w
		if radius <= 0.0 or absf(turn) < 0.01:
			_add_line(plan, cursor, vertex)
			middles[index] = plan.size()
			cursor = vertex
			continue
		var tangent: float = radius * tan(absf(turn) * 0.5)
		var from: Vector2 = vertex - into * tangent
		_add_line(plan, cursor, from)
		var center: Vector2 = from + into.orthogonal() * -signf(turn) * radius
		var parts: int = ceili(radius * absf(turn))
		for part: int in parts:
			plan.append(center + (from - center).rotated(turn * part / parts))
		middles[index] = plan.size() - (parts >> 1)
		cursor = vertex + out * tangent

	# Distancia en planta de cada punto, para repartir las muestras y las alturas.
	var distances := PackedFloat32Array([0.0])
	for index: int in range(1, plan.size()):
		distances.append(distances[index - 1] + plan[index].distance_to(plan[index - 1]))
	var length: float = distances[-1] + plan[-1].distance_to(plan[0])
	var keys := PackedFloat32Array([0.0])
	for index: int in range(1, count):
		keys.append(distances[mini(middles[index], plan.size() - 1)])
	keys.append(length)

	var samples: int = ceili(length / COARSE)
	var spacing: float = length / samples
	var flat := PackedVector2Array()
	var heights := PackedFloat32Array()
	var near: int = 0
	var segment: int = 0
	for index: int in samples:
		var offset: float = index * spacing
		while near < plan.size() - 1 and distances[near + 1] <= offset:
			near += 1
		var next: float = distances[near + 1] if near + 1 < plan.size() else length
		var along: float = inverse_lerp(distances[near], next, offset) \
				if next > distances[near] else 0.0
		flat.append(plan[near].lerp(plan[(near + 1) % plan.size()], along))
		while segment < count - 1 and offset >= keys[segment + 1]:
			segment += 1
		var weight: float = inverse_lerp(keys[segment], keys[segment + 1], offset)
		heights.append(lerpf(VERTICES[segment].y, VERTICES[(segment + 1) % count].y,
				clampf(weight, 0.0, 1.0)))

	var points: Array[Vector3] = []
	for index: int in samples:
		var height: float = 0.0
		for other: int in range(index - SMOOTH, index + SMOOTH + 1):
			height += heights[posmod(other, samples)]
		points.append(Vector3(flat[index].x, height / (SMOOTH * 2 + 1), flat[index].y))

	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	for index: int in samples + 1:
		var handle: Vector3 = (points[(index + 1) % samples]
				- points[(index - 1 + samples) % samples]) / 6.0
		curve.add_point(points[index % samples], -handle, handle)
	return curve


static func _flat(index: int) -> Vector2:
	var vertex: Vector4 = VERTICES[posmod(index, VERTICES.size())]
	return Vector2(vertex.x, vertex.z)


static func _add_line(plan: PackedVector2Array, from: Vector2, to: Vector2) -> void:
	var parts: int = ceili(from.distance_to(to))
	for part: int in parts:
		plan.append(from.lerp(to, float(part) / parts))
