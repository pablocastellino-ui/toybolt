extends RefCounted
## Mesada con bacha, hornallas apagadas, alacenas, campana y utensilios colgados.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

## A ras de la calzada, que está a 36.
const TOP: float = 35.97
const WEST: float = -226.0
const EAST: float = 336.0
const NORTH: float = -238.0
## Borde sur del lado norte y borde oeste del lado este.
const FRONT: float = -140.0
const SIDE: float = 232.0
const SOUTH: float = 96.0
## Alacenas: centro sobre el eje X y altura de su base sobre la mesada.
const CABINETS: Array[float] = [140.0, -124.0]
const CABINET_LIFT: float = 14.0
## Igual que Room.HEIGHT, que no se puede precargar aquí: depende de este script.
const CEILING: float = 110.0


static func build(builder: TrackBuilder) -> void:
	_add_cabinet(builder, Vector2(WEST, NORTH), Vector2(EAST, FRONT))
	_add_cabinet(builder, Vector2(SIDE, FRONT), Vector2(EAST, SOUTH))
	_add_doors(builder)
	_add_sink(builder, Vector3(-40.0, TOP, -226.0))
	_add_stoves(builder)
	_add_hanging(builder)


static func covers(point: Vector3) -> bool:
	return point.x > WEST and point.x < EAST and point.z > NORTH \
			and (point.z < FRONT or (point.x > SIDE and point.z < SOUTH))


static func _box(builder: TrackBuilder, center: Vector3, size: Vector3, color: Color,
		solid: bool = true) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, center), size, color, solid)


static func _add_cabinet(builder: TrackBuilder, from: Vector2, to: Vector2) -> void:
	var middle: Vector2 = (from + to) * 0.5
	var size: Vector2 = to - from
	_box(builder, Vector3(middle.x, (TOP - 2.0) * 0.5, middle.y),
			Vector3(size.x - 1.0, TOP - 2.0, size.y - 1.0), Color("#C9C2B2"))
	_box(builder, Vector3(middle.x, TOP - 1.0, middle.y), Vector3(size.x, 2.0, size.y),
			Color("#9C9890"))


static func _add_doors(builder: TrackBuilder) -> void:
	for index: int in 18:
		var x: float = WEST + 15.0 + index * 25.0
		if x > SIDE:
			break
		_box(builder, Vector3(x, 15.0, FRONT - 0.2), Vector3(22.0, 26.0, 0.6), Colors.CREAM, false)
		_box(builder, Vector3(x + 7.0, 24.0, FRONT + 0.6), Vector3(1.0, 6.0, 1.0), Colors.STEEL,
				false)
	for index: int in 9:
		var z: float = FRONT + 14.0 + index * 26.0
		_box(builder, Vector3(SIDE + 0.2, 15.0, z), Vector3(0.6, 26.0, 23.0), Colors.CREAM, false)
		_box(builder, Vector3(SIDE - 0.6, 24.0, z - 7.0), Vector3(1.0, 6.0, 1.0), Colors.STEEL,
				false)


static func _add_sink(builder: TrackBuilder, center: Vector3) -> void:
	_box(builder, center + Vector3(0, 0.05, 0), Vector3(30.0, 0.1, 15.0), Colors.STEEL_DARK, false)
	for side: float in [-1.0, 1.0]:
		_box(builder, center + Vector3(0, 0.6, side * 7.8), Vector3(32.0, 1.2, 1.0), Colors.STEEL)
		_box(builder, center + Vector3(side * 15.5, 0.6, 0), Vector3(1.0, 1.2, 15.0), Colors.STEEL)
	# Canilla detrás de la bacha, lejos de la pista.
	builder.add_cylinder(center + Vector3(19.0, 6.0, -4.0), 0.9, 12.0, Colors.STEEL)
	_box(builder, center + Vector3(15.0, 11.5, -4.0), Vector3(9.0, 1.2, 1.2), Colors.STEEL)


static func _add_stoves(builder: TrackBuilder) -> void:
	_box(builder, Vector3(165.0, TOP + 0.05, -224.0), Vector3(70.0, 0.1, 14.0), Colors.INK, false)
	for x: float in [140.0, 165.0, 190.0]:
		var center := Vector3(x, TOP + 0.5, -224.0)
		builder.add_torus(center, 4.2, 5.2, Colors.STEEL_DARK)
		builder.add_torus(center, 1.6, 2.4, Colors.STEEL)
		for turn: float in [0.0, PI * 0.5]:
			builder.add_box(Transform3D(Basis(Vector3.UP, turn), center + Vector3.UP * 0.5),
					Vector3(11.0, 0.5, 0.7), Colors.STEEL_DARK)
	# Olla apagada sobre una hornalla.
	builder.add_cylinder(Vector3(140.0, TOP + 4.5, -224.0), 4.6, 7.0, Colors.STEEL)


# Lo que obliga a un avión a esquivar: cada cosa ocupa un solo nivel de vuelo.
static func _add_hanging(builder: TrackBuilder) -> void:
	# Alacenas del lado norte, sobre el nivel alto, y campana.
	for x: float in CABINETS:
		_box(builder, Vector3(x, TOP + 26.0, -212.0), Vector3(26.0, 24.0, 26.0), Colors.CREAM)
		_box(builder, Vector3(x, TOP + 18.0, -198.5), Vector3(1.0, 5.0, 1.0), Colors.STEEL, false)
		var strip := BoxMesh.new()
		strip.size = Vector3(20.0, 0.4, 1.2)
		builder.add_glow(strip, Transform3D(Basis.IDENTITY, Vector3(x, TOP + CABINET_LIFT - 0.2,
				-206.0)), Colors.GLOW_COUNTER.lightened(0.5))
	_box(builder, Vector3(175.0, TOP + 17.0, -220.0), Vector3(56.0, 5.0, 30.0), Colors.STEEL)
	_box(builder, Vector3(175.0, TOP + 32.0, -229.0), Vector3(20.0, 26.0, 12.0), Colors.STEEL)
	# Utensilios sobre las curvas del lado este, en el nivel del medio.
	for data: Array in [[Vector3(280, 36, -68), -5.0], [Vector3(282, 36, 28), 5.0]]:
		if builder.definition.is_arena():
			break
		var offset: float = builder.definition.closest_offset(data[0])
		if builder.definition.point_at(offset).distance_to(data[0]) > 20.0:
			continue
		_add_utensil(builder, builder.at(offset, data[1], 10.0))


static func _add_utensil(builder: TrackBuilder, bottom: Vector3) -> void:
	builder.add_cylinder(bottom + Vector3.UP * 1.5, 2.3, 3.0, Colors.STEEL)
	builder.add_cylinder(bottom + Vector3.UP * 11.0, 0.6, 16.0, Colors.WOOD_DARK, false)
	# El hilo llega al techo.
	var thread: float = CEILING - bottom.y - 18.0
	builder.add_cylinder(bottom + Vector3.UP * (18.0 + thread * 0.5), 0.15, thread, Colors.INK,
			false)
