extends RefCounted
## Recorrido de la Cocina: planta suavizada y perfil de altura separado, para que las
## pendientes no tengan sobresaltos.

## Puntos en orden de carrera: la posición en planta y la altura que se alcanza en ellos.
## La salida es el primero, sobre el piso y bajo la mesa, mirando a +X.
const POINTS: Array[Vector3] = [
	# Salida y recta bajo la mesa, entre patas de sillas.
	Vector3(-95, 0, 110), Vector3(-50, 0, 110), Vector3(0, 0, 110), Vector3(50, 0, 110),
	Vector3(95, 0, 108), Vector3(122, 0, 92), Vector3(130, 0, 65), Vector3(130, 0, 35),
	Vector3(118, 0, 12),
	# Primera pasada del piso, hacia el oeste, y curva en U.
	Vector3(95, 0, 5), Vector3(55, 0, 5), Vector3(10, 0, 5), Vector3(-40, 0, 5),
	Vector3(-85, 0, 5), Vector3(-112, 0, -4), Vector3(-122, 0, -24), Vector3(-112, 0, -45),
	# Subida sobre libros y tablas.
	Vector3(-88, 0, -52), Vector3(-45, 7.5, -52), Vector3(0, 17, -52), Vector3(45, 27, -52),
	Vector3(68, 30, -48),
	# Puente de bandeja sobre la primera pasada y entrada a la mesa.
	Vector3(80, 30, -30), Vector3(82, 30, -5), Vector3(80, 30, 20), Vector3(68, 30, 42),
	# Mesa puesta: ida, curva en U y vuelta por el borde.
	Vector3(45, 30, 55), Vector3(10, 30, 55), Vector3(-50, 30, 55), Vector3(-105, 30, 55),
	Vector3(-126, 30, 62), Vector3(-133, 30, 80), Vector3(-126, 30, 98),
	Vector3(-105, 30, 105), Vector3(-60, 30, 105), Vector3(-10, 30, 105), Vector3(40, 30, 105),
	# Puente a la mesada.
	Vector3(80, 33, 102), Vector3(125, 36, 93), Vector3(163, 36, 79), Vector3(176, 36, 52),
	# Mesada: lado este y lado norte, con las especias.
	Vector3(176, 36, 15), Vector3(176, 36, -40), Vector3(176, 36, -88),
	Vector3(167, 36, -114), Vector3(143, 36, -124), Vector3(112, 36, -124),
	Vector3(82, 36, -115), Vector3(50, 36, -129), Vector3(18, 36, -115),
	Vector3(-12, 36, -124), Vector3(-60, 36, -124), Vector3(-108, 36, -124),
	Vector3(-148, 36, -122),
	# Bajada de cartón por el oeste.
	Vector3(-173, 33, -108), Vector3(-183, 27, -78), Vector3(-183, 15, -25),
	Vector3(-183, 3, 35), Vector3(-181, 0, 68), Vector3(-166, 0, 97), Vector3(-138, 0, 110),
]

## Separación de las muestras de la planta y de los puntos de la curva final.
const FINE: float = 1.0
const COARSE_STEPS: int = 4
## Media ventana, en muestras, con la que se redondean los cambios de pendiente.
const SMOOTH: int = 7


static func create() -> Curve3D:
	var plan := Curve3D.new()
	plan.bake_interval = 0.5
	var count: int = POINTS.size()
	var flat: Array[Vector3] = []
	for point: Vector3 in POINTS:
		flat.append(Vector3(point.x, 0.0, point.z))
	for index: int in count + 1:
		var tangent: Vector3 = (flat[(index + 1) % count] - flat[(index - 1 + count) % count]) / 6.0
		plan.add_point(flat[index % count], -tangent, tangent)
	var length: float = plan.get_baked_length()

	# Distancia en planta de cada punto, para interpolar su altura.
	var keys := PackedFloat32Array()
	for index: int in count:
		keys.append(plan.get_closest_offset(flat[index]) if index > 0 else 0.0)
	keys.append(length)

	var samples: int = ceili(length / FINE / COARSE_STEPS) * COARSE_STEPS
	var step: float = length / samples
	var heights := PackedFloat32Array()
	var segment: int = 0
	for index: int in samples:
		var offset: float = index * step
		while segment < count - 1 and offset >= keys[segment + 1]:
			segment += 1
		var weight: float = inverse_lerp(keys[segment], keys[segment + 1], offset)
		heights.append(lerpf(POINTS[segment].y, POINTS[(segment + 1) % count].y,
				clampf(weight, 0.0, 1.0)))

	var points: Array[Vector3] = []
	for index: int in range(0, samples, COARSE_STEPS):
		var height: float = 0.0
		for near: int in range(index - SMOOTH, index + SMOOTH + 1):
			height += heights[posmod(near, samples)]
		var point: Vector3 = plan.sample_baked(index * step, true)
		point.y = height / (SMOOTH * 2 + 1)
		points.append(point)

	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	var total: int = points.size()
	for index: int in total + 1:
		var tangent: Vector3 = (points[(index + 1) % total]
				- points[(index - 1 + total) % total]) / 6.0
		curve.add_point(points[index % total], -tangent, tangent)
	return curve
