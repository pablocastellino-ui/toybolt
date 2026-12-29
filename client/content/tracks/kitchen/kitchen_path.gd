extends RefCounted
## Recorrido de la Cocina. El algoritmo del trazado es el común (theme/track_path.gd).

const TrackPath: GDScript = preload("res://content/tracks/theme/track_path.gd")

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

static func create(vertices: Array[Vector4] = VERTICES) -> Curve3D:
	return TrackPath.create(vertices)
