extends "res://content/tracks/track_builder.gd"
## Pista de prueba: genera calzada, muros, rampa y obstáculos desde la curva central.

const CapsuleScatter: GDScript = preload("res://content/tracks/capsule_scatter.gd")

const HALF_WIDTH: float = 10.0
const WALL_HEIGHT: float = 5.0
const RAMP_LENGTH: float = 18.0
const RAMP_HEIGHT: float = 3.0
## Puntos de control, como fracción de la vuelta.
const CHECKPOINTS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8]
const CAPSULE_SEED: int = 14
const CAPSULE_CELLS: int = 8

# Recorrido en sentido de carrera. La salida está en el origen, mirando a -Z.
const POINTS: Array[Vector3] = [
	Vector3(0, 0, 0), Vector3(0, 0, -128), Vector3(0, 0, -230), Vector3(22, 0, -290),
	Vector3(82, 1, -322), Vector3(166, 4, -328), Vector3(240, 8, -304),
	Vector3(286, 8, -248), Vector3(294, 8, -174), Vector3(294, 6, -110),
	Vector3(294, 1, -46), Vector3(294, 0, 18), Vector3(282, 0, 70),
	Vector3(250, 0, 92), Vector3(218, 0, 70), Vector3(206, 0, 18),
	Vector3(206, 0, -36), Vector3(182, 0, -86), Vector3(206, 0, -136),
	Vector3(198, 0, -190), Vector3(166, 0, -224), Vector3(118, 0, -226),
	Vector3(88, 0, -192), Vector3(82, 0, -138), Vector3(82, 0, -64),
	Vector3(82, 0, 10), Vector3(82, 0, 60), Vector3(68, 0, 104),
	Vector3(36, 0, 122), Vector3(10, 0, 102), Vector3(0, 0, 56),
]


func ramps() -> Array[Dictionary]:
	return [{"at": Vector3(82, 0, -82), "length": RAMP_LENGTH}]


func _populate() -> void:
	definition.curve = curve_through(POINTS)
	definition.half_width = HALF_WIDTH
	definition.corridor_half_width = HALF_WIDTH
	definition.gate_half_width = HALF_WIDTH + 3.0
	_build_road()
	_build_walls()
	add_ramp(definition.closest_offset(Vector3(82, 0, -82)), HALF_WIDTH, RAMP_LENGTH,
			RAMP_HEIGHT, Color(0.95, 0.62, 0.15))
	_build_column(definition.closest_offset(Vector3(294, 6, -110)), 4.75)
	_build_arch(definition.closest_offset(Vector3(0, 0, -148)))
	_build_start_line()
	place_checkpoints(CHECKPOINTS)
	place_spawns()
	# Con paredes: ninguna afuera.
	CapsuleScatter.build(definition, create_world(), CAPSULE_SEED, CAPSULE_CELLS, 0.0, 2)


func _build_road() -> void:
	var count: int = segment_count()
	var step: float = definition.length() / count
	var carpet_from: float = definition.closest_offset(Vector3(198, 0, -190))
	var carpet_to: float = definition.closest_offset(Vector3(88, 0, -192))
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
	for lateral: float in [-9.1, 9.1]:
		add_box(Transform3D(forward, at(offset, lateral, 6.0)), Vector3(1.2, 12.0, 1.2), red)
	add_box(Transform3D(forward, at(offset, 0.0, 12.6)), Vector3(19.6, 1.6, 1.6), red)


func _build_start_line() -> void:
	add_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)),
			Vector3(HALF_WIDTH * 2.0, 0.02, 1.2), Color.WHITE, false)
