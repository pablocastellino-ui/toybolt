extends RefCounted
## Objetos del piso, apoyos de los tramos elevados y lo que cuelga sobre ellos.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")

const SUPPORT_SPACING: float = 26.0
const SUPPORT_SIZE: float = 11.0


static func build(builder: TrackBuilder) -> void:
	_add_supports(builder)
	_add_floor_objects(builder)
	_add_hanging(builder)


# Pilas de libros bajo los puentes y rampas, sin invadir pasadas más bajas.
static func _add_supports(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	var covers: Array[Color] = [Colors.SAGE, Colors.CLAY, Colors.TILE, Colors.CARDBOARD]
	var offset: float = 0.0
	var index: int = 0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		var top: float = point.y - 1.7
		if top > 1.0 and not _on_furniture(point) and _is_free(track, point):
			var y: float = 0.0
			while y < top - 0.01:
				var height: float = minf(3.0, top - y)
				var turn := Basis(Vector3.UP, (index % 5 - 2) * 0.09)
				builder.add_box(Transform3D(turn, Vector3(point.x, y + height * 0.5, point.z)),
						Vector3(SUPPORT_SIZE, height, SUPPORT_SIZE - 2.0),
						covers[index % covers.size()])
				builder.add_box(Transform3D(turn, Vector3(point.x, y + height * 0.5, point.z)),
						Vector3(SUPPORT_SIZE + 0.1, height * 0.6, SUPPORT_SIZE - 2.6),
						Colors.CERAMIC, false)
				y += height
				index += 1
		offset += SUPPORT_SPACING


static func _on_furniture(point: Vector3) -> bool:
	var table: bool = point.x > Table.WEST and point.x < Table.EAST \
			and point.z > Table.NORTH and point.z < Table.SOUTH
	var counter: bool = point.x > Counter.WEST and (point.z < Counter.FRONT
			or (point.x > Counter.SIDE and point.z < Counter.SOUTH))
	return table or counter


# Ningún tramo más bajo pasa cerca.
static func _is_free(track: TrackDefinition, point: Vector3) -> bool:
	var offset: float = 0.0
	while offset < track.length():
		var other: Vector3 = track.point_at(offset)
		if other.y < point.y - 8.0 \
				and Vector2(other.x - point.x, other.z - point.z).length() < 16.0:
			return false
		offset += 4.0
	return true


static func _add_floor_objects(builder: TrackBuilder) -> void:
	# Caja de cereal, botellas y leche, entre las pasadas del piso.
	_box(builder, Vector3(30.0, 6.0, -23.0), Vector3(9.0, 12.0, 4.0), 0.3, Colors.MUSTARD)
	_box(builder, Vector3(-45.0, 4.5, -23.0), Vector3(3.6, 9.0, 3.6), -0.4, Colors.CERAMIC)
	for spot: Vector2 in [Vector2(-20, -25), Vector2(-15, -21), Vector2(70, -22)]:
		builder.add_cylinder(Vector3(spot.x, 5.0, spot.y), 1.7, 10.0, Colors.SAGE)
		builder.add_cylinder(Vector3(spot.x, 11.0, spot.y), 0.7, 2.0, Colors.CLAY)
	# Plato de la mascota y una cuchara olvidada.
	builder.add_cylinder(Vector3(100.0, 1.4, 55.0), 6.0, 2.8, Colors.CLAY, true, 5.0)
	builder.add_torus(Vector3(100.0, 2.8, 55.0), 3.6, 5.0, Colors.CERAMIC)
	_box(builder, Vector3(10.0, 0.4, 32.0), Vector3(14.0, 0.5, 1.4), 0.5, Colors.STEEL)
	builder.add_cylinder(Vector3(16.5, 0.5, 28.4), 2.0, 0.7, Colors.STEEL)
	# Tacho y bolsa de papel en los rincones.
	builder.add_cylinder(Vector3(-192.0, 14.0, -125.0), 9.0, 28.0, Colors.STEEL_DARK, true, 10.0)
	_box(builder, Vector3(175.0, 8.0, -20.0), Vector3(14.0, 16.0, 10.0), 0.2, Colors.CARDBOARD)


static func _box(builder: TrackBuilder, center: Vector3, size: Vector3, turn: float,
		color: Color) -> void:
	builder.add_box(Transform3D(Basis(Vector3.UP, turn), center), size, color)


# Fruteras colgadas sobre la subida y la primera pasada: se esquivan por el costado.
static func _add_hanging(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	for data: Array in [[Vector3(50, 0, 5), 5.0], [Vector3(-10, 14, -52), -5.0]]:
		var offset: float = track.closest_offset(data[0])
		var bottom: Vector3 = builder.at(offset, data[1], 6.0)
		builder.add_cylinder(bottom + Vector3.UP * 2.0, 1.6, 4.0, Colors.WOOD, true, 2.4)
		builder.add_cylinder(bottom + Vector3.UP * 34.0, 0.15, 60.0, Colors.INK, false)
