extends RefCounted
## Objetos del piso, apoyos de los tramos elevados y lo que cuelga sobre ellos.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")

## Objetos grandes a los costados: modelo de art/kitchen/build_jumps.py, apoyo, giro, y medio
## tamaño de la colisión. Todos lejos de la calzada; sin alto no llevan colisión.
const GIANTS: Array[Array] = [
	# Mesa, entre la segunda y la tercera pasada.
	["mug", Vector3(-73, Table.TOP, 164), 0.7, Vector3(1.75, 1.9, 1.75)],
	["pitcher", Vector3(-39, Table.TOP, 162), -0.6, Vector3(2.8, 4.6, 2.8)],
	["shaker", Vector3(-107, Table.TOP, 172), 0.0, Vector3(1.0, 1.85, 1.0)],
	["shaker", Vector3(-103.5, Table.TOP, 170), 0.0, Vector3(1.0, 1.85, 1.0)],
	# Mesada, contra la pared del fondo.
	["toaster", Vector3(24, Counter.TOP, -227), -0.15, Vector3(6.0, 3.8, 3.5)],
	["jar", Vector3(44, Counter.TOP, -227), 1.4, Vector3(3.9, 4.6, 3.9)],
	["crock", Vector3(58, Counter.TOP, -228), 0.4, Vector3(3.0, 5.0, 3.0)],
	["kettle", Vector3(190, Counter.TOP + 1.2, -224), 0.5, Vector3(3.9, 3.4, 3.9)],
	["jar", Vector3(308, Counter.TOP, -226), 1.9, Vector3(3.9, 4.6, 3.9)],
	["spoon", Vector3(286, Counter.TOP, -226), 0.35, Vector3.ZERO],
]

const SUPPORT_SPACING: float = 30.0
const SUPPORT_SIZE: float = 16.0


static func build(builder: TrackBuilder) -> void:
	_add_supports(builder)
	_add_floor_objects(builder)
	_add_hanging(builder)
	_add_giants(builder)


static func _add_giants(builder: TrackBuilder) -> void:
	for data: Array in GIANTS:
		var half: Vector3 = data[3]
		if half == Vector3.ZERO or not giant_fits(builder.definition, data):
			continue
		var center: Vector3 = data[1] + Vector3.UP * half.y
		if data[0] == "toaster":
			_box(builder, center, half * 2.0, data[2], Colors.STEEL)
		else:
			builder.add_cylinder(center, half.x, half.y * 2.0, Colors.CLAY)
		# La malla simple solo se ve sin la escena horneada.
		builder.get_child(builder.get_child_count() - 1).set_meta(TrackBuilder.MODELED, true)


## Si un objeto grande queda lejos de la calzada de este recorrido.
static func giant_fits(track: TrackDefinition, data: Array) -> bool:
	var half: Vector3 = data[3]
	return Road.clearance(track, data[1]) > Road.SHOULDER + maxf(half.x, half.z) + 5.0


# Pilas de libros bajo los puentes y rampas, sin invadir pasadas más bajas.
static func _add_supports(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	var covers: Array[Color] = [Colors.SAGE, Colors.CLAY, Colors.TILE, Colors.CARDBOARD]
	var offset: float = 0.0
	var index: int = 0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		# En las pendientes, la pila llega hasta el punto más bajo que cubre.
		var top: float = minf(point.y, minf(track.point_at(offset - 10.0).y,
				track.point_at(offset + 10.0).y)) - 1.7
		if top > 1.0 and not _on_furniture(point) and _is_free(track, point):
			var y: float = 0.0
			while y < top - 0.01:
				var height: float = minf(3.0, top - y)
				var turn := Basis(Vector3.UP, (index % 5 - 2) * 0.09)
				builder.add_box(Transform3D(turn, Vector3(point.x, y + height * 0.5, point.z)),
						Vector3(SUPPORT_SIZE, height, SUPPORT_SIZE - 3.0),
						covers[index % covers.size()])
				builder.add_box(Transform3D(turn, Vector3(point.x, y + height * 0.5, point.z)),
						Vector3(SUPPORT_SIZE + 0.1, height * 0.6, SUPPORT_SIZE - 3.6),
						Colors.CERAMIC, false)
				y += height
				index += 1
		offset += SUPPORT_SPACING


static func _on_furniture(point: Vector3) -> bool:
	return Table.covers(point) or Counter.covers(point)


# Ningún tramo más bajo pasa cerca.
static func _is_free(track: TrackDefinition, point: Vector3) -> bool:
	var offset: float = 0.0
	while offset < track.length():
		var other: Vector3 = track.point_at(offset)
		if other.y < point.y - 4.0 and Vector2(other.x - point.x, other.z - point.z).length() \
				< Road.SHOULDER + 3.0 + SUPPORT_SIZE * 0.6:
			return false
		offset += 3.0
	return true


static func _add_floor_objects(builder: TrackBuilder) -> void:
	# Cereal, leche y botellas, solo donde quedan lejos de la pista.
	for data: Array in [[Vector3(30, 0, -115), 0.3], [Vector3(-55, 0, -112), -0.4],
			[Vector3(150, 0, -118), 0.8]]:
		if _is_far(builder, data[0]):
			_box(builder, data[0] + Vector3.UP * 6.0, Vector3(9.0, 12.0, 4.0), data[1],
					Colors.MUSTARD)
	for spot: Vector3 in [Vector3(290, 0, -110), Vector3(300, 0, -95), Vector3(-230, 0, 60),
			Vector3(285, 0, 160)]:
		if _is_far(builder, spot):
			builder.add_cylinder(spot + Vector3.UP * 5.0, 1.7, 10.0, Colors.SAGE)
			builder.add_cylinder(spot + Vector3.UP * 11.0, 0.7, 2.0, Colors.CLAY)
	# Plato de la mascota, tacho y bolsa de papel.
	builder.add_cylinder(Vector3(270.0, 1.4, 120.0), 8.0, 2.8, Colors.CLAY, true, 6.5)
	builder.add_torus(Vector3(270.0, 2.8, 120.0), 4.8, 6.6, Colors.CERAMIC)
	builder.add_cylinder(Vector3(-322.0, 14.0, -222.0), 9.0, 28.0, Colors.STEEL_DARK, true, 10.0)
	_box(builder, Vector3(300.0, 9.0, 160.0), Vector3(16.0, 18.0, 12.0), 0.2, Colors.CARDBOARD)


static func _is_far(builder: TrackBuilder, spot: Vector3) -> bool:
	return Road.clearance(builder.definition, spot) >= Table.SMALL_CLEARANCE


static func _box(builder: TrackBuilder, center: Vector3, size: Vector3, turn: float,
		color: Color) -> void:
	builder.add_box(Transform3D(Basis(Vector3.UP, turn), center), size, color)


# Fruteras colgadas en el nivel de vuelo del medio: se esquivan por el costado, por
# arriba o por abajo.
static func _add_hanging(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	for data: Array in [[Vector3(216, 0, -35), 6.0], [Vector3(-150, 16, -118), -6.0]]:
		if track.is_arena():
			break
		var offset: float = track.closest_offset(data[0])
		if track.point_at(offset).distance_to(data[0]) > 25.0:
			continue
		var bottom: Vector3 = builder.at(offset, data[1], 10.0)
		builder.add_cylinder(bottom + Vector3.UP * 2.0, 1.6, 4.0, Colors.WOOD, true, 2.4)
		# El hilo llega al techo.
		var thread: float = Counter.CEILING - bottom.y - 4.0
		builder.add_cylinder(bottom + Vector3.UP * (4.0 + thread * 0.5), 0.15, thread,
				Colors.INK, false)
