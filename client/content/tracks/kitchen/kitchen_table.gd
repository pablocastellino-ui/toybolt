extends RefCounted
## Mesa puesta, sus patas, las sillas entre las que pasa la salida y la lámpara colgante.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const WEST: float = -155.0
const EAST: float = 45.0
const NORTH: float = 35.0
const SOUTH: float = 113.5
const TOP: float = 29.9
const THICKNESS: float = 2.0


static func build(builder: TrackBuilder) -> void:
	_add_table(builder)
	for x: float in [-58.0, 25.0]:
		_add_chair(builder, x, 110.0)
	_add_settings(builder)
	_add_lamp(builder, Vector3(-30.0, 45.0, 55.0))


static func _box(builder: TrackBuilder, center: Vector3, size: Vector3, color: Color,
		solid: bool = true) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, center), size, color, solid)


static func _add_table(builder: TrackBuilder) -> void:
	_box(builder, Vector3((WEST + EAST) * 0.5, TOP - THICKNESS * 0.5, (NORTH + SOUTH) * 0.5),
			Vector3(EAST - WEST, THICKNESS, SOUTH - NORTH), Colors.WOOD)
	# Mantel central, entre las dos pasadas.
	_box(builder, Vector3(-52.0, TOP + 0.02, 80.0), Vector3(150.0, 0.06, 30.0),
			Colors.CREAM, false)
	for leg: Vector2 in [Vector2(-148, 44), Vector2(36, 44), Vector2(-140, 88), Vector2(36, 92)]:
		builder.add_cylinder(Vector3(leg.x, (TOP - THICKNESS) * 0.5, leg.y), 2.2,
				TOP - THICKNESS, Colors.WOOD_DARK, true, 3.2)


static func _add_chair(builder: TrackBuilder, x: float, z: float) -> void:
	for dx: float in [-10.5, 10.5]:
		for dz: float in [-10.5, 10.5]:
			var back: bool = dz > 0.0
			var height: float = 38.0 if back else 17.0
			builder.add_cylinder(Vector3(x + dx, height * 0.5, z + dz), 1.1, height,
					Colors.WOOD_DARK)
	_box(builder, Vector3(x, 17.6, z), Vector3(24.0, 1.4, 24.0), Colors.WOOD_LIGHT)
	for y: float in [27.0, 35.0]:
		_box(builder, Vector3(x, y, z + 10.5), Vector3(21.0, 4.0, 1.0), Colors.WOOD_LIGHT)


# Platos, vasos, cubiertos y fuentes a la escala de 40 u por metro.
static func _add_settings(builder: TrackBuilder) -> void:
	for x: float in [-105.0, -75.0, -45.0, -15.0, 15.0]:
		for z: float in [71.0, 89.0]:
			_add_plate(builder, Vector3(x, TOP, z))
			builder.add_cylinder(Vector3(x + 8.0, TOP + 2.4, z - 3.0 if z < 80.0 else z + 3.0),
					1.3, 4.8, Color(0.75, 0.86, 0.9, 0.45), true, 1.6)
			_box(builder, Vector3(x - 7.0, TOP + 0.15, z), Vector3(0.8, 0.3, 8.0), Colors.STEEL,
					false)
			_box(builder, Vector3(x - 8.6, TOP + 0.08, z), Vector3(3.4, 0.16, 9.0), Colors.CLAY,
					false)
	builder.add_cylinder(Vector3(-30.0, TOP + 1.6, 80.0), 4.0, 3.2, Colors.SAGE, true, 6.0)
	for fruit: Vector3 in [Vector3(-32, 4, 79), Vector3(-28, 4, 81), Vector3(-30, 4, 83)]:
		var sphere := SphereMesh.new()
		sphere.radius = 1.7
		sphere.height = 3.4
		builder.add_mesh(sphere, Transform3D(Basis.IDENTITY, Vector3(fruit.x, TOP + fruit.y, fruit.z)),
				Colors.MUSTARD)
	builder.add_cylinder(Vector3(-90.0, TOP + 6.0, 80.0), 2.0, 12.0, Colors.SAGE, true, 1.0)
	builder.add_cylinder(Vector3(34.0, TOP + 2.0, 80.0), 1.8, 4.0, Colors.CLAY)
	builder.add_torus(Vector3(36.2, TOP + 2.2, 80.0), 0.7, 1.2, Colors.CLAY)
	# Servilletero y salero en la cabecera.
	_box(builder, Vector3(-118.0, TOP + 2.5, 80.0), Vector3(2.0, 5.0, 7.0), Colors.CERAMIC)
	builder.add_cylinder(Vector3(-112.0, TOP + 2.5, 76.0), 1.2, 5.0, Colors.CERAMIC)


static func _add_plate(builder: TrackBuilder, center: Vector3) -> void:
	builder.add_cylinder(center + Vector3.UP * 0.35, 3.8, 0.7, Colors.CERAMIC, true, 5.0)
	builder.add_torus(center + Vector3.UP * 0.72, 3.5, 4.0, Colors.TILE)


static func _add_lamp(builder: TrackBuilder, bottom: Vector3) -> void:
	builder.add_cylinder(bottom + Vector3.UP * 2.5, 4.5, 5.0, Colors.SAGE, true, 1.5)
	builder.add_cylinder(bottom + Vector3.UP * 36.0, 0.35, 60.0, Colors.INK, false)
	var bulb := SphereMesh.new()
	bulb.radius = 1.6
	bulb.height = 3.2
	builder.add_mesh(bulb, Transform3D(Basis.IDENTITY, bottom + Vector3.UP * 0.2), Colors.CERAMIC)
