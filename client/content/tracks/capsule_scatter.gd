extends RefCounted
## Reparte las cápsulas al azar a lo largo de la pista y a sus costados (RF-14), con semilla
## fija: cliente y servidor arman la misma lista.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

## Cada tramo de la vuelta recibe la misma cantidad, en puntos al azar: así ninguna zona
## queda vacía y no se ve un patrón.
const PER_CELL: int = 4
const ROAD_MARGIN: float = 2.0
## Franja de afuera, desde el borde de la calzada.
const OUTSIDE: Vector2 = Vector2(3.0, 16.0)
## Separación en planta: nunca una al lado de otra ni una encima de otra.
const SPACING: float = 10.0
## Dos cápsulas con más diferencia de altura están en pisos distintos de la pista.
const SAME_FLOOR: float = 24.0
## Espacio libre alrededor de cada una; la esfera sube para no tocar el suelo.
const FREE_RADIUS: float = 1.5
const FREE_LIFT: float = 0.6
const ATTEMPTS: int = 90


## cells: tramos de la vuelta. outside_share: proporción fuera de la calzada. repairs:
## reparaciones por vuelta en cada altura.
static func build(definition: TrackDefinition, world: SimWorld, random_seed: int, cells: int,
		outside_share: float, repairs: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var heights: Array[float] = TrackBuilder.CAPSULE_HEIGHTS
	# Las reparaciones van primero: son pocas y no pueden faltar. En el aire, el doble que en
	# el suelo, repartidas entre las alturas.
	for airborne: bool in [false, true]:
		var count: int = repairs * 2 if airborne else repairs
		for index: int in count:
			var height: float = heights[1 + index % (heights.size() - 1)] if airborne \
					else heights[0]
			_add(definition, world, random, float(index) / count, 1.0 / count, height, 0.0,
					CapsuleSpot.Type.REPAIR)
	for airborne: bool in [false, true]:
		for index: int in cells * PER_CELL:
			var height: float = heights[random.randi_range(1, heights.size() - 1)] \
					if airborne else heights[0]
			_add(definition, world, random, float(index / PER_CELL) / cells, 1.0 / cells, height,
					outside_share, CapsuleSpot.Type.POWERUP)


# Prueba lugares hasta que uno cumple todo. Si afuera no hay sitio, va en la calzada.
static func _add(definition: TrackDefinition, world: SimWorld, random: RandomNumberGenerator,
		from: float, span: float, height: float, outside_share: float,
		type: CapsuleSpot.Type) -> void:
	var outside: bool = random.randf() < outside_share
	for attempt: int in ATTEMPTS:
		if attempt == ATTEMPTS / 2:
			outside = false
		var offset: float = (from + random.randf() * span) * definition.length()
		var limit: float = definition.half_width - ROAD_MARGIN
		var lateral: float = random.randf_range(-limit, limit)
		if outside:
			lateral = (definition.half_width + random.randf_range(OUTSIDE.x, OUTSIDE.y)) \
					* (1.0 if random.randf() < 0.5 else -1.0)
		var center: Vector3 = definition.point_at(offset) + Vector3.UP * height
		var point: Vector3 = center + definition.side_at(offset) * lateral
		if not _is_apart(definition, point) or world.raycast(center, point).hit \
				or world.overlap_sphere(point + Vector3.UP * FREE_LIFT, FREE_RADIUS).hit:
			continue
		var airborne: bool = height != TrackBuilder.CAPSULE_HEIGHTS[0]
		if not airborne and not _has_floor(world, point, height):
			continue
		var spot := CapsuleSpot.new(point, type)
		spot.airborne = airborne
		spot.off_road = outside
		definition.capsules.append(spot)
		return


static func _is_apart(definition: TrackDefinition, point: Vector3) -> bool:
	for other: CapsuleSpot in definition.capsules:
		if absf(other.position.y - point.y) < SAME_FLOOR and Vector2(other.position.x - point.x,
				other.position.z - point.z).length() < SPACING:
			return false
	return true


# Suelo a la altura esperada bajo la cápsula y a su alrededor: ni huecos ni rampas.
static func _has_floor(world: SimWorld, point: Vector3, height: float) -> bool:
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1),
			Vector2(0, -1)]:
		var from: Vector3 = point + Vector3(corner.x, 0.0, corner.y) * FREE_RADIUS
		var hit: SimHit = world.raycast(from, from + Vector3.DOWN * (height + 1.0))
		if not hit.hit or absf(point.y - height - hit.position.y) > 0.5:
			return false
	return true
