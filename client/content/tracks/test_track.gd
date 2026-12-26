extends "res://content/tracks/track_builder.gd"
## Pista de prueba: genera calzada, muros, rampa y obstáculos desde la curva central.

const HALF_WIDTH: float = 8.0
const WALL_HEIGHT: float = 5.0
const RAMP_LENGTH: float = 14.0
const RAMP_HEIGHT: float = 3.0
## Puntos de control y filas de cápsulas, como fracción de la vuelta.
const CHECKPOINTS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8]
const CAPSULE_ROWS: Array[float] = [0.13, 0.33, 0.55, 0.74, 0.9]
const REPAIRS: Array[float] = [0.47, 0.84]

# Recorrido en sentido de carrera. La salida está en el origen, mirando a -Z.
const POINTS: Array[Vector3] = [
	Vector3(0, 0, 0), Vector3(0, 0, -64), Vector3(0, 0, -115), Vector3(11, 0, -145),
	Vector3(41, 1, -161), Vector3(83, 4, -164), Vector3(120, 8, -152),
	Vector3(143, 8, -124), Vector3(147, 8, -87), Vector3(147, 6, -55),
	Vector3(147, 1, -23), Vector3(147, 0, 9), Vector3(141, 0, 35),
	Vector3(125, 0, 46), Vector3(109, 0, 35), Vector3(103, 0, 9),
	Vector3(103, 0, -18), Vector3(91, 0, -43), Vector3(103, 0, -68),
	Vector3(99, 0, -95), Vector3(83, 0, -112), Vector3(59, 0, -113),
	Vector3(44, 0, -96), Vector3(41, 0, -69), Vector3(41, 0, -32),
	Vector3(41, 0, 5), Vector3(41, 0, 30), Vector3(34, 0, 52),
	Vector3(18, 0, 61), Vector3(5, 0, 51), Vector3(0, 0, 28),
]


func _populate() -> void:
	definition.curve = curve_through(POINTS)
	definition.half_width = HALF_WIDTH
	definition.corridor_half_width = HALF_WIDTH
	_build_road()
	_build_walls()
	add_ramp(definition.closest_offset(Vector3(41, 0, -41)), HALF_WIDTH, RAMP_LENGTH,
			RAMP_HEIGHT, Color(0.95, 0.62, 0.15))
	_build_column(definition.closest_offset(Vector3(147, 6, -55)), 3.8)
	_build_arch(definition.closest_offset(Vector3(0, 0, -74)))
	_build_start_line()
	place_race_points(CHECKPOINTS, CAPSULE_ROWS, REPAIRS, [-4.0, 0.0, 4.0])
	place_spawns()


func _build_road() -> void:
	var count: int = segment_count()
	var step: float = definition.length() / count
	var carpet_from: float = definition.closest_offset(Vector3(99, 0, -95))
	var carpet_to: float = definition.closest_offset(Vector3(44, 0, -96))
	var hard := PackedVector3Array()
	var hard_dark := PackedVector3Array()
	var carpet := PackedVector3Array()
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		var quad := PackedVector3Array()
		add_quad(quad, at(from, -HALF_WIDTH, 0.0), at(to, -HALF_WIDTH, 0.0),
				at(to, HALF_WIDTH, 0.0), at(from, HALF_WIDTH, 0.0))
		# Los arreglos empaquetados se copian al asignarlos: se añade a cada uno.
		if from >= carpet_from and from < carpet_to:
			carpet.append_array(quad)
		elif floori(index / 4.0) % 2 == 0:
			hard.append_array(quad)
		else:
			hard_dark.append_array(quad)
	add_body(hard, Color(0.36, 0.38, 0.42), HARD)
	add_body(hard_dark, Color(0.31, 0.33, 0.37), HARD)
	add_body(carpet, Color(0.55, 0.2, 0.45), CARPET)


func _build_walls() -> void:
	var count: int = segment_count()
	var step: float = definition.length() / count
	var light := PackedVector3Array()
	var dark := PackedVector3Array()
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		var quads := PackedVector3Array()
		for side: float in [-HALF_WIDTH, HALF_WIDTH]:
			add_quad(quads, at(from, side, -0.5), at(to, side, -0.5),
					at(to, side, WALL_HEIGHT), at(from, side, WALL_HEIGHT))
		if floori(index / 3.0) % 2 == 0:
			light.append_array(quads)
		else:
			dark.append_array(quads)
	add_body(light, Color(0.86, 0.78, 0.62, 1.0), HARD)
	add_body(dark, Color(0.64, 0.45, 0.3, 1.0), HARD)


func _build_column(offset: float, lateral: float) -> void:
	add_box(Transform3D(heading_at(offset), at(offset, lateral, 10.0)),
			Vector3(2.0, 22.0, 2.0), Color(0.2, 0.7, 0.55))


func _build_arch(offset: float) -> void:
	var forward: Basis = heading_at(offset)
	var red := Color(0.85, 0.25, 0.25)
	for lateral: float in [-7.3, 7.3]:
		add_box(Transform3D(forward, at(offset, lateral, 6.0)), Vector3(1.2, 12.0, 1.2), red)
	add_box(Transform3D(forward, at(offset, 0.0, 12.6)), Vector3(15.8, 1.6, 1.6), red)


func _build_start_line() -> void:
	add_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)),
			Vector3(HALF_WIDTH * 2.0, 0.02, 1.2), Color.WHITE, false)
