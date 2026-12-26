extends RefCounted
## Calzada de la Cocina por tramos, con bordes bajos hechos de materiales del lugar.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const HALF_WIDTH: float = 8.0
## Borde visible: bajo, para que la cámara vea la curva siguiente.
const RIM_HEIGHT: float = 1.2
const RIM_WIDTH: float = 0.9
## Colisión invisible del borde: un auto no la salta sin querer.
const FENCE_HEIGHT: float = 3.6
const RAMP_FENCE_HEIGHT: float = 7.0
const RAMP_LENGTH: float = 14.0
const RAMP_HEIGHT: float = 3.0
## Largo del borde abierto sobre la mesa: quien se sale cae al piso.
const GAP_LENGTH: float = 28.0

## Tramos: distancia donde empiezan, dos tonos de calzada, dos tonos de borde y largo de cada tono.
## La distancia se da con un punto cercano de la pista.
const ZONES: Array[Dictionary] = [
	# Piso bajo la mesa: camino de juntas y palitos de madera.
	{"from": Vector3(-95, 0, 110), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": [Color("#D2B48C"), Color("#8C6B4E")], "block": 8.0},
	# Repasador.
	{"from": Vector3(52, 0, 5), "road": [Color("#8E9C86"), Color("#C9CBB8")],
			"rim": [Color("#B08270"), Color("#E8E2D6")], "block": 4.0, "carpet": true},
	{"from": Vector3(12, 0, 5), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": [Color("#D2B48C"), Color("#8C6B4E")], "block": 8.0},
	# Subida: lomos de libros.
	{"from": Vector3(-88, 0, -52), "road": [Color("#7D8791"), Color("#9A8C80")],
			"rim": [Color("#E8E2D6"), Color("#B08270")], "block": 14.0},
	# Puente: bandeja metálica.
	{"from": Vector3(68, 30, -48), "road": [Color("#8D9498"), Color("#868D91")],
			"rim": [Color("#C5C8CA"), Color("#5F656A")], "block": 10.0},
	# Mesa: camino de mesa.
	{"from": Vector3(45, 30, 55), "road": [Color("#8796A3"), Color("#7F8E9B")],
			"rim": [Color("#E8E2D6"), Color("#B9A266")], "block": 6.0},
	# Puente a la mesada: tabla larga.
	{"from": Vector3(46, 30, 105), "road": [Color("#B98A5E"), Color("#AD8057")],
			"rim": [Color("#8C6B4E"), Color("#D2B48C")], "block": 12.0},
	# Mesada de piedra.
	{"from": Vector3(176, 36, 52), "road": [Color("#99969C"), Color("#928F95")],
			"rim": [Color("#E8E2D6"), Color("#A9BCC9")], "block": 6.0},
	# Bajada de cartón.
	{"from": Vector3(-150, 36, -122), "road": [Color("#B39670"), Color("#A88C68")],
			"rim": [Color("#8F7759"), Color("#E8E2D6")], "block": 10.0},
	{"from": Vector3(-166, 0, 97), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": [Color("#D2B48C"), Color("#8C6B4E")], "block": 8.0},
]


static func build(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	var count: int = builder.segment_count()
	var step: float = track.length() / count
	var starts := PackedFloat32Array()
	for index: int in ZONES.size():
		starts.append(track.closest_offset(ZONES[index]["from"]) if index > 0 else 0.0)
	var ramp: float = ramp_start(track)
	var gap: float = gap_start(track)
	# Los triángulos se agrupan por color para dibujarlos juntos.
	var visible: Dictionary = {}
	var hard := PackedVector3Array()
	var carpet := PackedVector3Array()
	var fence := PackedVector3Array()
	var zone: int = 0
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		while zone < ZONES.size() - 1 and from >= starts[zone + 1]:
			zone += 1
		var data: Dictionary = ZONES[zone]
		var tone: int = floori((from - starts[zone]) / float(data["block"])) % 2
		var road := PackedVector3Array()
		TrackBuilder.add_quad(road, builder.at(from, -HALF_WIDTH, 0.0),
				builder.at(to, -HALF_WIDTH, 0.0), builder.at(to, HALF_WIDTH, 0.0),
				builder.at(from, HALF_WIDTH, 0.0))
		if data.get("carpet", false):
			carpet.append_array(road)
		else:
			hard.append_array(road)
		_collect(visible, data["road"][tone], road)
		_add_thickness(builder, visible, from, to)
		var middle: float = from + step * 0.5
		var near_ramp: bool = middle > ramp - 10.0 and middle < ramp + RAMP_LENGTH + 30.0
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and middle > gap and middle < gap + GAP_LENGTH:
				_add_warning(builder, visible, from, to, index)
				continue
			_add_fence(builder, fence, from, to, side * HALF_WIDTH,
					RAMP_FENCE_HEIGHT if near_ramp else FENCE_HEIGHT)
			_add_rim(builder, visible, data["rim"][tone], from, to, side)
	builder.add_collision(hard, TrackBuilder.HARD)
	builder.add_collision(carpet, TrackBuilder.CARPET)
	builder.add_collision(fence)
	for color: Color in visible:
		builder.add_faces(visible[color], color)
	builder.add_ramp(ramp, HALF_WIDTH, RAMP_LENGTH, RAMP_HEIGHT, Colors.CARDBOARD_DARK)
	_add_markings(builder, ramp)


## Rampa de cartón en la primera pasada del piso.
static func ramp_start(track: TrackDefinition) -> float:
	return track.closest_offset(Vector3(-24, 0, 5))


static func gap_start(track: TrackDefinition) -> float:
	return track.closest_offset(Vector3(-46, 30, 105))


static func _collect(groups: Dictionary, color: Color, faces: PackedVector3Array) -> void:
	var group: PackedVector3Array = groups.get(color, PackedVector3Array())
	group.append_array(faces)
	groups[color] = group


static func _add_fence(builder: TrackBuilder, faces: PackedVector3Array, from: float,
		to: float, lateral: float, height: float) -> void:
	TrackBuilder.add_quad(faces, builder.at(from, lateral, -0.5), builder.at(to, lateral, -0.5),
			builder.at(to, lateral, height), builder.at(from, lateral, height))


static func _add_rim(builder: TrackBuilder, groups: Dictionary, color: Color, from: float,
		to: float, side: float) -> void:
	var inner: float = side * HALF_WIDTH
	var outer: float = side * (HALF_WIDTH + RIM_WIDTH)
	var bevel: float = side * (HALF_WIDTH + 0.25)
	var faces := PackedVector3Array()
	# Cara interior, bisel, techo y cara exterior.
	var profile: Array[Vector2] = [Vector2(inner, 0.0), Vector2(inner, RIM_HEIGHT - 0.3),
			Vector2(bevel, RIM_HEIGHT), Vector2(outer, RIM_HEIGHT), Vector2(outer, -0.1)]
	for index: int in profile.size() - 1:
		var a: Vector2 = profile[index]
		var b: Vector2 = profile[index + 1]
		TrackBuilder.add_quad(faces, builder.at(from, a.x, a.y), builder.at(to, a.x, a.y),
				builder.at(to, b.x, b.y), builder.at(from, b.x, b.y))
	_collect(groups, color, faces)


# Canto y base de los tramos elevados, para que no sean una lámina.
static func _add_thickness(builder: TrackBuilder, groups: Dictionary, from: float,
		to: float) -> void:
	var height: float = builder.definition.point_at(from).y
	if height < 0.5:
		return
	var depth: float = minf(1.6, height)
	var wide: float = HALF_WIDTH + RIM_WIDTH
	var faces := PackedVector3Array()
	for side: float in [-wide, wide]:
		TrackBuilder.add_quad(faces, builder.at(from, side, -depth), builder.at(to, side, -depth),
				builder.at(to, side, -0.05), builder.at(from, side, -0.05))
	TrackBuilder.add_quad(faces, builder.at(from, -wide, -depth), builder.at(to, -wide, -depth),
			builder.at(to, wide, -depth), builder.at(from, wide, -depth))
	_collect(groups, Colors.WOOD_DARK, faces)


# Franjas de peligro en el borde sin protección.
static func _add_warning(builder: TrackBuilder, groups: Dictionary, from: float, to: float,
		index: int) -> void:
	var faces := PackedVector3Array()
	TrackBuilder.add_quad(faces, builder.at(from, HALF_WIDTH - 1.2, 0.05),
			builder.at(to, HALF_WIDTH - 1.2, 0.05), builder.at(to, HALF_WIDTH, 0.05),
			builder.at(from, HALF_WIDTH, 0.05))
	_collect(groups, Colors.HAZARD if index % 2 == 0 else Colors.INK, faces)


static func _add_markings(builder: TrackBuilder, ramp: float) -> void:
	var track: TrackDefinition = builder.definition
	var chevrons := PackedVector3Array()
	# Flechas pintadas antes de cada curva fuerte y de la rampa.
	var offset: float = 0.0
	var last: float = -60.0
	while offset < track.length():
		var now: Vector3 = track.direction_at(offset + 14.0)
		var later: Vector3 = track.direction_at(offset + 30.0)
		var bend: float = Vector2(now.x, now.z).angle_to(Vector2(later.x, later.z))
		if absf(bend) > 0.55 and offset - last > 55.0:
			for index: int in 3:
				_add_chevron(builder, chevrons, offset + index * 3.0, signf(bend))
			last = offset
		offset += 4.0
	for index: int in 2:
		_add_chevron(builder, chevrons, ramp - 9.0 + index * 3.0, 0.0)
	builder.add_faces(chevrons, Colors.CREAM)
	for column: int in 8:
		for row: int in 2:
			var lateral: float = -7.0 + column * 2.0
			var color: Color = Colors.CREAM if (column + row) % 2 == 0 else Colors.INK
			builder.add_box(Transform3D(builder.heading_at(0.0),
					builder.at(-0.5 + row, lateral, 0.03)), Vector3(2.0, 0.02, 1.0), color, false)


# Punta de flecha; turn la corre hacia el lado de la curva que viene.
static func _add_chevron(builder: TrackBuilder, faces: PackedVector3Array, offset: float,
		turn: float) -> void:
	var shift: float = turn * 2.5
	for side: float in [-1.0, 1.0]:
		TrackBuilder.add_quad(faces, builder.at(offset + 1.6, shift, 0.06),
				builder.at(offset + 0.4, shift, 0.06),
				builder.at(offset - 1.4, shift + side * 3.0, 0.06),
				builder.at(offset - 0.2, shift + side * 3.0, 0.06))
