extends RefCounted
## Calzada de la Cocina, sin barandas (RF-85). Sobre el piso y los muebles solo hay colisión:
## el recorrido lo muestra la guía virtual (track_guide.gd). Se ven los puentes, las rampas y
## el repasador, que son objetos.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")

## Media calzada; en puentes y rampas la superficie sigue hasta SHOULDER.
const HALF_WIDTH: float = 10.0
const SHOULDER: float = 12.5
## Alturas de piso, mesa y mesada bajo la calzada (un poco por debajo de ella).
const SURFACE_GAP: float = 0.03
## Desde esta separación del mueble o del piso, el tramo es un puente.
const BRIDGE_GAP: float = 0.06
## Rampas: punto de la curva donde empiezan, largo, altura, media anchura y corrimiento.
## Las que tienen gap son saltos (TrackBuilder.jump_profile): hueco, altura del objeto que se
## salta, largo de la nariz de la recepción y modelo (art/kitchen/build_jumps.py).
const RAMPS: Array[Dictionary] = [
	# Piso, en la recta de salida: repasador doblado.
	{"at": Vector3(40, 0, 175), "length": 23.5, "height": 2.06, "half": 10.0, "lateral": 0.0,
			"gap": 10.0, "bottom": 0.9, "rise": 3.0, "model": "repasador"},
	# Puente a la mesada: solo media calzada.
	{"at": Vector3(150, 31, 183), "length": 16.0, "height": 2.5, "half": 5.0, "lateral": 5.0},
	# Mesa, tercera pasada: fuente con agua. No más alta: los aviones pasan a 6 u.
	{"at": Vector3(-100, 30, 223), "length": 32.5, "height": 3.97, "half": 10.0, "lateral": 0.0,
			"gap": 16.0, "bottom": 1.2, "rise": 5.0, "model": "fuente"},
	# Mesada, recta norte: tabla de cortar.
	{"at": Vector3(242, 36, -190), "length": 28.0, "height": 2.93, "half": 10.0, "lateral": 0.0,
			"gap": 14.0, "bottom": 1.6, "rise": 3.0, "model": "tabla"},
]
## Tramos: distancia donde empiezan, dos tonos de calzada, borde y largo de cada tono.
## La distancia se da con un punto cercano de la pista.
const ZONES: Array[Dictionary] = [
	# Piso bajo la mesa: camino de juntas.
	{"from": Vector3(-140, 0, 175), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": Color("#8C6B4E"), "block": 8.0},
	# Repasador.
	{"from": Vector3(216, 0, 50), "road": [Color("#8E9C86"), Color("#C9CBB8")],
			"rim": Color("#E8E2D6"), "block": 4.0, "carpet": true},
	{"from": Vector3(142, 0, -78), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": Color("#8C6B4E"), "block": 8.0},
	# Subida: lomos de libros.
	{"from": Vector3(-226, 0, -118), "road": [Color("#7D8791"), Color("#9A8C80")],
			"rim": Color("#B08270"), "block": 14.0},
	# Puente: bandeja metálica.
	{"from": Vector3(-90, 30, -80), "road": [Color("#8D9498"), Color("#868D91")],
			"rim": Color("#5F656A"), "block": 10.0},
	# Mesa: camino de mesa.
	{"from": Vector3(-90, 30, 45), "road": [Color("#8796A3"), Color("#7F8E9B")],
			"rim": Color("#B9A266"), "block": 6.0},
	# Puente a la mesada: tabla larga.
	{"from": Vector3(90, 30, 223), "road": [Color("#B98A5E"), Color("#AD8057")],
			"rim": Color("#D2B48C"), "block": 12.0},
	# Mesada de piedra.
	{"from": Vector3(268, 36, 105), "road": [Color("#99969C"), Color("#928F95")],
			"rim": Color("#A9BCC9"), "block": 6.0},
	# Bajada de cartón.
	{"from": Vector3(-240, 36, -182), "road": [Color("#B39670"), Color("#A88C68")],
			"rim": Color("#E8E2D6"), "block": 10.0},
	{"from": Vector3(-316, 0, 165), "road": [Color("#938A7E"), Color("#8B8276")],
			"rim": Color("#8C6B4E"), "block": 8.0},
]


static func build(builder: TrackBuilder, ramps: Array[Dictionary],
		zones: Array[Dictionary]) -> void:
	var track: TrackDefinition = builder.definition
	var count: int = builder.segment_count()
	var step: float = track.length() / count
	var starts := PackedFloat32Array()
	for index: int in zones.size():
		starts.append(track.closest_offset(zones[index]["from"]) if index > 0 else 0.0)
	# Los triángulos se agrupan por color para dibujarlos juntos.
	var visible: Dictionary = {}
	var hard := PackedVector3Array()
	var carpet := PackedVector3Array()
	var zone: int = 0
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		while zone < zones.size() - 1 and from >= starts[zone + 1]:
			zone += 1
		var data: Dictionary = zones[zone]
		var tone: int = floori((from - starts[zone]) / float(data["block"])) % 2
		var road: PackedVector3Array = _strip(builder, from, to, -HALF_WIDTH, HALF_WIDTH, 0.0)
		if data.get("carpet", false):
			carpet.append_array(road)
			_collect(visible, data["road"][tone], road)
		else:
			hard.append_array(road)
		if _is_elevated(track, from) or _is_elevated(track, to):
			if not data.get("carpet", false):
				_collect(visible, data["road"][tone], road)
			for side: float in [-1.0, 1.0]:
				var shoulder: PackedVector3Array = _strip(builder, from, to, side * HALF_WIDTH,
						side * SHOULDER, 0.0)
				hard.append_array(shoulder)
				_collect(visible, data["rim"], shoulder)
			_add_thickness(builder, visible, from, to)
	builder.add_collision(hard, TrackBuilder.HARD)
	builder.add_collision(carpet, TrackBuilder.CARPET)
	for color: Color in visible:
		builder.add_faces(visible[color], color)
	# Macizas: sin micro-relieves de triángulos y sin hueco donde quede algo metido.
	builder.solid_ramps = true
	for ramp: Dictionary in ramps:
		if ramp.has("gap"):
			builder.add_jump(ramp_start(track, ramp), ramp, Colors.CLAY)
			continue
		builder.add_ramp(ramp_start(track, ramp), ramp["half"], ramp["length"], ramp["height"],
				Colors.CARDBOARD_DARK, ramp["lateral"])


static func ramp_start(track: TrackDefinition, ramp: Dictionary) -> float:
	return track.closest_offset(ramp["at"])


## Altura del mueble o del piso bajo un punto de la calzada.
static func ground_height(point: Vector3) -> float:
	if point.y > Counter.TOP - 4.0 and Counter.covers(point):
		return Counter.TOP
	if point.y > Table.TOP - 3.0 and Table.covers(point):
		return Table.TOP
	return 0.0


## Distancia en planta desde un punto hasta el eje, contando solo la calzada a menos de
## band en altura. Sirve para no poner objetos encima de ella.
static func clearance(track: TrackDefinition, point: Vector3, band: float = 8.0) -> float:
	var best: float = INF
	var offset: float = 0.0
	while offset < track.length():
		var other: Vector3 = track.point_at(offset)
		if absf(other.y - point.y) < band:
			best = minf(best, Vector2(other.x - point.x, other.z - point.z).length_squared())
		offset += 3.0
	return sqrt(best)


static func _is_elevated(track: TrackDefinition, offset: float) -> bool:
	var point: Vector3 = track.point_at(offset)
	return absf(point.y - ground_height(point)) > BRIDGE_GAP


static func _strip(builder: TrackBuilder, from: float, to: float, left: float, right: float,
		height: float) -> PackedVector3Array:
	var faces := PackedVector3Array()
	TrackBuilder.add_quad(faces, builder.at(from, left, height), builder.at(to, left, height),
			builder.at(to, right, height), builder.at(from, right, height))
	return faces


static func _collect(groups: Dictionary, color: Color, faces: PackedVector3Array) -> void:
	var group: PackedVector3Array = groups.get(color, PackedVector3Array())
	group.append_array(faces)
	groups[color] = group


# Canto y base de los tramos elevados, para que no sean una lámina.
static func _add_thickness(builder: TrackBuilder, groups: Dictionary, from: float,
		to: float) -> void:
	var height: float = builder.definition.point_at(from).y
	if height < 0.5:
		return
	var depth: float = minf(1.6, height)
	var faces := PackedVector3Array()
	for side: float in [-SHOULDER, SHOULDER]:
		TrackBuilder.add_quad(faces, builder.at(from, side, -depth), builder.at(to, side, -depth),
				builder.at(to, side, -0.05), builder.at(from, side, -0.05))
	TrackBuilder.add_quad(faces, builder.at(from, -SHOULDER, -depth),
			builder.at(to, -SHOULDER, -depth), builder.at(to, SHOULDER, -depth),
			builder.at(from, SHOULDER, -depth))
	_collect(groups, Colors.WOOD_DARK, faces)
