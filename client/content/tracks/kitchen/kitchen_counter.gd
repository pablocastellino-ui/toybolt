extends RefCounted
## Mesada con bacha, hornallas apagadas, especias, alacenas, campana y utensilios colgados.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const TOP: float = 35.9
const WEST: float = -150.0
const EAST: float = 202.0
const NORTH: float = -150.0
## Borde sur del lado norte y borde oeste del lado este.
const FRONT: float = -95.0
const SIDE: float = 150.0
const SOUTH: float = 95.0


static func build(builder: TrackBuilder) -> void:
	_add_cabinet(builder, Vector2(WEST, NORTH), Vector2(EAST, FRONT))
	_add_cabinet(builder, Vector2(SIDE, FRONT), Vector2(EAST, SOUTH))
	_add_doors(builder)
	_add_sink(builder, Vector3(-55.0, TOP, -104.0))
	_add_stoves(builder)
	_add_spices(builder)
	_add_hanging(builder)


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
	for index: int in 12:
		var x: float = WEST + 15.0 + index * 25.0
		if x > SIDE:
			break
		_box(builder, Vector3(x, 15.0, FRONT - 0.2), Vector3(22.0, 26.0, 0.6), Colors.CREAM, false)
		_box(builder, Vector3(x + 7.0, 24.0, FRONT + 0.6), Vector3(1.0, 6.0, 1.0), Colors.STEEL,
				false)
	for index: int in 7:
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
	builder.add_cylinder(center + Vector3(17.0, 6.0, 4.0), 0.9, 12.0, Colors.STEEL)
	_box(builder, center + Vector3(13.0, 11.5, 4.0), Vector3(9.0, 1.2, 1.2), Colors.STEEL)


static func _add_stoves(builder: TrackBuilder) -> void:
	_box(builder, Vector3(45.0, TOP + 0.05, -142.5), Vector3(70.0, 0.1, 14.0), Colors.INK, false)
	for x: float in [20.0, 45.0, 70.0]:
		var center := Vector3(x, TOP + 0.5, -142.0)
		builder.add_torus(center, 4.2, 5.2, Colors.STEEL_DARK)
		builder.add_torus(center, 1.6, 2.4, Colors.STEEL)
		for turn: float in [0.0, PI * 0.5]:
			builder.add_box(Transform3D(Basis(Vector3.UP, turn), center + Vector3.UP * 0.5),
					Vector3(11.0, 0.5, 0.7), Colors.STEEL_DARK)
	# Olla apagada sobre una hornalla.
	builder.add_cylinder(Vector3(20.0, TOP + 4.5, -142.0), 4.6, 7.0, Colors.STEEL)


# Frascos fuera de la calzada, del lado interior de cada curva de la chicana.
static func _add_spices(builder: TrackBuilder) -> void:
	var fills: Array[Color] = [Colors.CLAY, Colors.MUSTARD, Colors.SAGE, Colors.WOOD_DARK]
	var index: int = 0
	for spot: Vector2 in [Vector2(98, -105), Vector2(82, -103), Vector2(66, -103),
			Vector2(50, -143), Vector2(34, -103), Vector2(18, -102), Vector2(2, -102),
			Vector2(112, -137), Vector2(84, -130), Vector2(20, -131), Vector2(-14, -137),
			Vector2(128, -110), Vector2(-16, -106)]:
		var base := Vector3(spot.x, TOP, spot.y)
		builder.add_cylinder(base + Vector3.UP * 2.0, 1.4, 4.0, fills[index % fills.size()])
		builder.add_cylinder(base + Vector3.UP * 4.4, 1.5, 0.8, Colors.STEEL_DARK)
		builder.add_cylinder(base + Vector3.UP * 2.0, 1.45, 1.6, Colors.CERAMIC, false)
		index += 1
	builder.add_cylinder(Vector3(194.0, TOP + 6.0, -130.0), 4.0, 12.0, Colors.CLAY)
	_box(builder, Vector3(194.0, TOP + 4.0, -60.0), Vector3(9.0, 8.0, 13.0), Colors.STEEL)
	_box(builder, Vector3(194.0, TOP + 6.0, 20.0), Vector3(4.0, 12.0, 9.0), Colors.MUSTARD)


# Lo que obliga a un avión a esquivar: todo queda por encima de la altura de un auto.
static func _add_hanging(builder: TrackBuilder) -> void:
	# Alacenas del lado norte, sobre la mitad de la pista, y campana.
	for x: float in [130.0, -100.0]:
		_box(builder, Vector3(x, TOP + 26.0, -138.0), Vector3(26.0, 24.0, 22.0), Colors.CREAM)
		_box(builder, Vector3(x, TOP + 18.0, -126.6), Vector3(1.0, 5.0, 1.0), Colors.STEEL, false)
	_box(builder, Vector3(45.0, TOP + 17.0, -136.0), Vector3(56.0, 5.0, 28.0), Colors.STEEL)
	_box(builder, Vector3(45.0, TOP + 32.0, -143.0), Vector3(20.0, 26.0, 12.0), Colors.STEEL)
	# Barral con utensilios sobre el lado este, alternando lados.
	_box(builder, Vector3(176.0, TOP + 24.0, -28.0), Vector3(1.0, 1.0, 90.0), Colors.STEEL_DARK,
			false)
	_add_utensil(builder, Vector3(181.5, TOP + 6.0, -5.0))
	_add_utensil(builder, Vector3(170.5, TOP + 6.0, -55.0))


static func _add_utensil(builder: TrackBuilder, bottom: Vector3) -> void:
	builder.add_cylinder(bottom + Vector3.UP * 2.0, 2.3, 3.0, Colors.STEEL)
	builder.add_cylinder(bottom + Vector3.UP * 11.0, 0.6, 16.0, Colors.WOOD_DARK)
	builder.add_cylinder(bottom + Vector3.UP * 30.0, 0.15, 24.0, Colors.INK, false)
