extends RefCounted
## Obstáculos sueltos de una pista (RF-86), con semilla fija: cliente y servidor arman la
## misma lista. Se apoyan con un rayo sobre la superficie ya construida.

## Los altos no se acercan al eje.
const TALL_LATERAL: float = 5.0
## Franja libre a cada lado de la línea central.
const CENTER_CLEARANCE: float = 2.0
const CAPSULE_CLEARANCE: float = 6.0
## Separación de los grupos a lo largo, y cuánto se abre cada uno.
const GROUP_LENGTH: float = 55.0
const GROUP_SPREAD: float = 9.0
const GROUP_SIZE: int = 4
const OFF_ROAD: Vector2 = Vector2(12.0, 22.0)
## Fuera de la calzada: estos por zona, más uno cada dos grupos.
const OFF_ROAD_PER_ZONE: int = 3
const ATTEMPTS: int = 60


## kinds: tipos (ids de content/movables) de cada zona, en el orden en que se reparten.
## tall: tipos que no se acercan al eje. narrow: zonas sin obstáculos fuera de la calzada.
static func build(definition: TrackDefinition, world: SimWorld, zones: Array[Dictionary],
		random_seed: int, kinds: Dictionary, tall: Array[String],
		narrow: Array[String] = []) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var next: Dictionary = {}
	var side: float = 1.0
	for zone: Dictionary in zones:
		var kind: String = zone["zone"]
		var from: float = zone["from"]
		var length: float = zone["to"] - from
		var groups: int = 2 * maxi(1, roundi(length / (2.0 * GROUP_LENGTH)))
		for group: int in groups:
			# Cada grupo ocupa una sola mitad: la otra queda libre.
			var middle: float = from + length * (group + 0.5) / groups
			side = -side
			for item: int in GROUP_SIZE:
				_add(definition, world, random, kind, kinds, tall, next, middle, GROUP_SPREAD,
						Vector2(CENTER_CLEARANCE, definition.half_width), side)
		if narrow.has(kind):
			continue
		for item: int in OFF_ROAD_PER_ZONE + groups / 2:
			side = -side
			_add(definition, world, random, kind, kinds, tall, next, from + length * 0.5,
					length * 0.45, OFF_ROAD, side)


# Prueba lugares hasta que uno cumple todo; si no hay, ese obstáculo se omite.
static func _add(definition: TrackDefinition, world: SimWorld, random: RandomNumberGenerator,
		zone: String, all_kinds: Dictionary, tall: Array[String], next: Dictionary,
		middle: float, spread: float, band: Vector2, side: float) -> void:
	var kinds: Array = all_kinds[zone]
	var index: int = next.get(zone, 0)
	next[zone] = index + 1
	var id: String = kinds[index % kinds.size()]
	var def: MovableDef = load("res://content/movables/%s.tres" % id) as MovableDef
	var radius: float = footprint(def)
	var on_road: bool = band.x < definition.half_width
	var low: float = maxf(band.x + radius, TALL_LATERAL if tall.has(id) else 0.0) \
			if on_road else band.x
	var high: float = maxf(low, band.y - radius) if on_road else band.y
	for attempt: int in ATTEMPTS:
		var offset: float = middle + random.randf_range(-spread, spread)
		var lateral: float = side * random.randf_range(low, high)
		var yaw: float = random.randf_range(-PI, PI)
		var point: Vector3 = definition.point_at(offset) + definition.side_at(offset) * lateral
		if not _is_apart(definition, point, radius, def.size.y):
			continue
		if not on_road and _crosses_road(definition, point, radius, offset):
			continue
		var height: float = _floor_height(world, point, radius)
		if is_nan(height):
			continue
		definition.movables.append(MovableSpot.new(def,
				Vector3(point.x, height + def.size.y * 0.5, point.z),
				Quaternion(Vector3.UP, yaw)))
		return


## Radio del contorno visto desde arriba.
static func footprint(def: MovableDef) -> float:
	if def.shape == MovableDef.Shape.BOX:
		return Vector2(def.size.x, def.size.z).length() * 0.5
	return def.size.x * 0.5


static func _is_apart(definition: TrackDefinition, point: Vector3, radius: float,
		height: float) -> bool:
	for capsule: CapsuleSpot in definition.capsules:
		var rise: float = capsule.position.y - point.y
		# Las del aire no estorban si el obstáculo no llega hasta ellas.
		if rise > -3.0 and rise < height + 3.0 and _flat_distance(capsule.position, point) \
				< CAPSULE_CLEARANCE + radius:
			return false
	for spot: MovableSpot in definition.movables:
		if absf(spot.position.y - point.y) < 12.0 and _flat_distance(spot.position, point) \
				< radius + footprint(spot.def) + 0.4:
			return false
	return true


# Fuera de la calzada de su tramo podría caer sobre la de otro.
static func _crosses_road(definition: TrackDefinition, point: Vector3, radius: float,
		offset: float) -> bool:
	var along: float = 0.0
	while along < definition.length():
		var sample: Vector3 = definition.point_at(along)
		if absf(definition.offset_delta(offset, along)) > 30.0 \
				and absf(sample.y - point.y) < 6.0 \
				and _flat_distance(sample, point) < definition.half_width + radius:
			return true
		along += 4.0
	return false


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Altura del apoyo; NAN si no hay suelo plano a la altura de la pista (hueco o decorado).
static func _floor_height(world: SimWorld, point: Vector3, radius: float) -> float:
	var height: float = NAN
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1),
			Vector2(0, -1)]:
		var from: Vector3 = point + Vector3(corner.x * radius, 11.0, corner.y * radius)
		var hit: SimHit = world.raycast(from, from + Vector3.DOWN * 14.0)
		if not hit.hit or hit.normal.y < 0.99 or absf(hit.position.y - point.y) > 0.6:
			return NAN
		if is_nan(height):
			height = hit.position.y
		elif absf(hit.position.y - height) > 0.12:
			return NAN
	return height
