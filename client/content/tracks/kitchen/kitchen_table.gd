extends RefCounted
## Mesa puesta, sus patas, los bancos entre los que pasa la salida y la lámpara colgante.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")

const WEST: float = -282.0
const EAST: float = 108.0
const NORTH: float = 38.0
const SOUTH: float = 238.0
## A ras de la calzada, que está a 30.
const TOP: float = 29.97
const THICKNESS: float = 2.0
## Boca de la lámpara colgante.
const LAMP: Vector3 = Vector3(10.0, 45.0, 55.0)
const PLATE_RADIUS: float = 5.0
## Los objetos medianos y chicos solo van fijos a esta distancia del eje (el resto son
## obstáculos sueltos, ver LOOSE_ZONES).
const SMALL_CLEARANCE: float = 30.0


static func build(builder: TrackBuilder) -> void:
	_add_table(builder)
	# En los otros recorridos la calzada pasa por otro lado: se quita lo que estorba.
	for x: float in [-120.0, -10.0]:
		if _has_room(builder, Vector3(x, 0.0, 175.0), 38.0) \
				or Road.clearance(builder.definition, Vector3(x, 0.0, 175.0)) < 3.0:
			_add_stool(builder, x, 175.0)
	if _has_room(builder, Vector3(150.0, 0.0, -108.0), 31.0):
		_add_chair(builder, 150.0, -108.0)
	_add_settings(builder)
	_add_lamp(builder, LAMP)


static func _has_room(builder: TrackBuilder, spot: Vector3, room: float) -> bool:
	return Road.clearance(builder.definition, spot) >= room


static func covers(point: Vector3) -> bool:
	return point.x > WEST and point.x < EAST and point.z > NORTH and point.z < SOUTH


static func _box(builder: TrackBuilder, center: Vector3, size: Vector3, color: Color,
		solid: bool = true) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, center), size, color, solid)


static func _add_table(builder: TrackBuilder) -> void:
	_box(builder, Vector3((WEST + EAST) * 0.5, TOP - THICKNESS * 0.5, (NORTH + SOUTH) * 0.5),
			Vector3(EAST - WEST, THICKNESS, SOUTH - NORTH), Colors.WOOD)
	# Mantel, a ras de la tabla.
	_box(builder, Vector3(-160.0, TOP + 0.005, 176.0), Vector3(200.0, 0.01, 56.0),
			Colors.LINEN, false)
	for leg: Vector2 in [Vector2(-272, 48), Vector2(-272, 196), Vector2(-150, 70),
			Vector2(20, 196), Vector2(96, 232), Vector2(60, 52)]:
		builder.add_cylinder(Vector3(leg.x, (TOP - THICKNESS) * 0.5, leg.y), 2.2,
				TOP - THICKNESS, Colors.WOOD_DARK, true, 3.2)


# Banco bajo la mesa: la salida pasa entre sus patas y el asiento queda sobre los aviones.
static func _add_stool(builder: TrackBuilder, x: float, z: float) -> void:
	for dx: float in [-14.0, 14.0]:
		for dz: float in [-18.0, 18.0]:
			builder.add_cylinder(Vector3(x + dx, 11.5, z + dz), 1.4, 23.0, Colors.WOOD_DARK)
	_box(builder, Vector3(x, 23.6, z), Vector3(32.0, 1.4, 40.0), Colors.WOOD_LIGHT)


static func _add_chair(builder: TrackBuilder, x: float, z: float) -> void:
	for dx: float in [-12.0, 12.0]:
		for dz: float in [-12.0, 12.0]:
			var back: bool = dz < 0.0
			var height: float = 46.0 if back else 22.0
			builder.add_cylinder(Vector3(x + dx, height * 0.5, z + dz), 1.3, height,
					Colors.WOOD_DARK)
	_box(builder, Vector3(x, 22.6, z), Vector3(28.0, 1.4, 28.0), Colors.WOOD_LIGHT)
	for y: float in [33.0, 42.0]:
		_box(builder, Vector3(x, y, z - 12.0), Vector3(24.0, 4.0, 1.0), Colors.WOOD_LIGHT)


# Platos, vasos, cubiertos y fuentes a la escala de 40 u por metro, donde no pasa la pista.
static func _add_settings(builder: TrackBuilder) -> void:
	var track: TrackDefinition = builder.definition
	for x: int in range(-260, 100, 34):
		for z: int in [58, 96, 176, 226]:
			var center := Vector3(x, TOP, z)
			var room: float = Road.clearance(track, center)
			if room < Road.SHOULDER + 3.0 + PLATE_RADIUS:
				continue
			_add_plate(builder, center)
			if room >= SMALL_CLEARANCE + 8.0:
				builder.add_cylinder(center + Vector3(8.0, 2.4, -3.0), 1.3, 4.8,
						Color(0.75, 0.86, 0.9, 0.45), true, 1.6)
			# Cubiertos y servilleta planos, sin colisión.
			_box(builder, center + Vector3(-6.0, 0.15, 0.0), Vector3(0.8, 0.3, 8.0),
					Colors.STEEL, false)


static func _add_plate(builder: TrackBuilder, center: Vector3) -> void:
	builder.add_cylinder(center + Vector3.UP * 0.35, 3.8, 0.7, Colors.CERAMIC, true,
			PLATE_RADIUS)
	builder.add_torus(center + Vector3.UP * 0.72, 3.5, 4.0, Colors.TILE)


# La pantalla queda solo en el nivel de vuelo más alto.
static func _add_lamp(builder: TrackBuilder, bottom: Vector3) -> void:
	builder.add_cylinder(bottom + Vector3.UP * 2.5, 4.5, 5.0, Colors.SAGE, true, 1.5)
	builder.add_cylinder(bottom + Vector3.UP * 36.0, 0.35, 60.0, Colors.INK, false)
	var bulb := SphereMesh.new()
	bulb.radius = 1.6
	bulb.height = 3.2
	builder.add_glow(bulb, Transform3D(Basis.IDENTITY, bottom + Vector3.UP * 0.2),
			Colors.GLOW_TABLE.lightened(0.5))
