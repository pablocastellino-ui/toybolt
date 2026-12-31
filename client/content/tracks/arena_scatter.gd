extends RefCounted
## Salidas, cápsulas y sueltos de una arena de batalla (RF-101, RF-105), con semilla fija:
## cliente y servidor arman las mismas listas. Primero recorre la arena en una grilla, como
## lo haría un auto, y después reparte solo en lugares a los que se llega y de los que se
## vuelve.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const CapsuleScatter: GDScript = preload("res://content/tracks/capsule_scatter.gd")
const TrackMovables: GDScript = preload("res://content/tracks/theme/track_movables.gd")
const TrackPath: GDScript = preload("res://content/tracks/theme/track_path.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")

const CELL: float = 7.0
const CAR_RADIUS: float = 1.1
const CAR_HEIGHT: float = 1.5
## Lo que puede subir un auto entre una celda y la siguiente (rampa de 17 grados).
const CLIMB: float = 2.5
## Alturas que comparten una celda cuentan como el mismo lugar si difieren menos que esto.
const LEVEL_STEP: float = 4.0
## Hasta esta altura sigue siendo "el piso" (una vereda).
const FLOOR_LEVEL: float = 8.0

const GROUND_CAPSULES: int = 260
const AIR_CAPSULES: int = 180
const CAPSULE_SPACING: float = 14.0
const REPAIR_SHARE: float = 0.1
const SPAWN_COUNT: int = 48
## Separaciones entre salidas que se prueban, en orden.
const SPAWN_SPACINGS: Array[float] = [30.0, 26.0, 22.0]
const SPAWN_AHEAD: float = 30.0
const SPAWN_AROUND: float = 6.0
const MOVABLES: int = 130
const MOVABLE_SPAWN_CLEARANCE: float = 9.0
const ATTEMPTS: int = 40000


## Curva cerrada rectangular a nivel del piso: la simulación la exige; nada la muestra.
static func loop(arena: Rect2) -> Curve3D:
	var inner: Rect2 = arena.grow(-60.0)
	var vertices: Array[Vector4] = [
		Vector4(inner.get_center().x, 0.0, inner.end.y, 0.0),
		Vector4(inner.end.x, 0.0, inner.end.y, 80.0),
		Vector4(inner.end.x, 0.0, inner.position.y, 80.0),
		Vector4(inner.position.x, 0.0, inner.position.y, 80.0),
		Vector4(inner.position.x, 0.0, inner.end.y, 80.0),
	]
	return TrackPath.create(vertices)


## Completa spawns, capsules y movables. kinds: ids de content/movables del ambiente.
static func build(definition: TrackDefinition, world: SimWorld, ramps: Array,
		random_seed: int, kinds: Array[String]) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var places: Array[Vector3] = reachable(world, definition.arena, random_seed)
	definition.reachable = PackedVector3Array(places)
	_add_spawns(definition, world, ramps, places, random)
	var cells: Dictionary[Vector2i, Array] = {}
	for place: Vector3 in places:
		var key: Vector2i = _cell(definition.arena, place)
		if not cells.has(key):
			cells[key] = []
		cells[key].append(place.y)
	_add_capsules(definition, world, ramps, cells, random)
	_add_movables(definition, world, ramps, cells, random, kinds)


## Lugares del piso y de los muebles (x, altura del suelo, z) a los que llega un auto desde
## un punto despejado y desde los que puede volver. Caer vale; subir solo de a poco.
static func reachable(world: SimWorld, arena: Rect2, random_seed: int) -> Array[Vector3]:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed + 1
	var columns: int = floori(arena.size.x / CELL)
	var rows: int = floori(arena.size.y / CELL)
	var best: Array[Vector3] = []
	var seen: Dictionary[Vector2i, bool] = {}
	# Un arranque encerrado daría una zona chica: se prueban otros.
	for attempt: int in 40:
		var start := Vector3(random.randf_range(arena.position.x, arena.end.x), 0.0,
				random.randf_range(arena.position.y, arena.end.y))
		var cell: Vector2i = _cell(arena, start)
		start = _center(arena, cell, 0.0)
		var height: float = _height(world, start, 0.0)
		if seen.has(cell) or is_nan(height) or height > 0.5 \
				or not _is_free(world, start, height):
			continue
		start.y = height
		var found: Array[Vector3] = flood(world, arena, start)
		for place: Vector3 in found:
			seen[_cell(arena, place)] = true
		if found.size() > best.size():
			best = found
		if best.size() > columns * rows / 3:
			break
	return best


## Celdas a las que se llega desde start (a la altura del suelo) y desde las que se vuelve.
static func flood(world: SimWorld, arena: Rect2, start: Vector3) -> Array[Vector3]:
	var size := Vector2i(floori(arena.size.x / CELL), floori(arena.size.y / CELL))
	var nodes: Array[Vector3] = [start]
	var index_of: Dictionary[Vector3i, int] = {_key(arena, start): 0}
	var back: Array[PackedInt32Array] = [PackedInt32Array()]
	var free: Dictionary[Vector3i, bool] = {}
	var next: int = 0
	while next < nodes.size():
		var from: Vector3 = nodes[next]
		var cell: Vector2i = _cell(arena, from)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other: Vector2i = cell + step
			if other.x < 0 or other.y < 0 or other.x >= size.x or other.y >= size.y:
				continue
			var to: Vector3 = _center(arena, other, from.y)
			var height: float = _height(world, to, from.y)
			if is_nan(height) or height > from.y + CLIMB:
				continue
			to.y = height
			var key: Vector3i = _key(arena, to)
			var drop: bool = height < from.y - CLIMB
			# Si ya se pasó en el otro sentido a la misma altura, el paso está libre.
			var walked: bool = not drop and index_of.has(key) and back[next].has(index_of[key])
			if not walked:
				if not free.has(key):
					free[key] = _is_free(world, to, height)
				var goal := Vector3(to.x, from.y if drop else height, to.z)
				if not free[key] or world.sweep_sphere(from + Vector3.UP * CAR_HEIGHT,
						goal - from, CAR_RADIUS).hit:
					continue
			if not index_of.has(key):
				index_of[key] = nodes.size()
				nodes.append(to)
				back.append(PackedInt32Array())
			back[index_of[key]].append(next)
		next += 1
	var returns := PackedByteArray()
	returns.resize(nodes.size())
	returns[0] = 1
	var queue := PackedInt32Array([0])
	var head: int = 0
	while head < queue.size():
		for source: int in back[queue[head]]:
			if returns[source] == 0:
				returns[source] = 1
				queue.append(source)
		head += 1
	var result: Array[Vector3] = []
	for index: int in nodes.size():
		if returns[index] == 1:
			result.append(nodes[index])
	return result


static func _cell(arena: Rect2, point: Vector3) -> Vector2i:
	return Vector2i(floori((point.x - arena.position.x) / CELL),
			floori((point.z - arena.position.y) / CELL))


static func _center(arena: Rect2, cell: Vector2i, height: float) -> Vector3:
	return Vector3(arena.position.x + (cell.x + 0.5) * CELL, height,
			arena.position.y + (cell.y + 0.5) * CELL)


static func _key(arena: Rect2, point: Vector3) -> Vector3i:
	var cell: Vector2i = _cell(arena, point)
	return Vector3i(cell.x, roundi(point.y / LEVEL_STEP), cell.y)


# Suelo bajo el punto, buscando desde un poco más arriba de la altura de partida.
static func _height(world: SimWorld, point: Vector3, from: float) -> float:
	var top := Vector3(point.x, from + CLIMB + 0.3, point.z)
	var hit: SimHit = world.raycast(top, top + Vector3.DOWN * (top.y + 3.0))
	return hit.position.y if hit.hit else NAN


static func _is_free(world: SimWorld, point: Vector3, height: float) -> bool:
	return not world.overlap_sphere(Vector3(point.x, height + CAR_HEIGHT, point.z),
			CAR_RADIUS).hit


# Suelo plano a la misma altura que el punto.
static func _is_level(world: SimWorld, point: Vector3) -> bool:
	var top: Vector3 = point + Vector3.UP * 1.0
	var hit: SimHit = world.raycast(top, top + Vector3.DOWN * 2.0)
	return hit.hit and hit.normal.y > 0.99 and absf(hit.position.y - point.y) < 0.3


# Distancia libre por delante, con suelo al mismo nivel: hasta limit.
static func _free_ahead(world: SimWorld, origin: Vector3, forward: Vector3,
		limit: float) -> float:
	var hit: SimHit = world.sweep_sphere(origin + Vector3.UP * CAR_HEIGHT, forward * limit,
			CAR_RADIUS)
	var free: float = hit.fraction * limit if hit.hit else limit
	var along: float = 5.0
	while along <= free:
		if not _is_level(world, origin + forward * along):
			return along - 5.0
		along += 5.0
	return free


static func _can_spawn(definition: TrackDefinition, world: SimWorld, ramps: Array,
		spot: Vector3) -> bool:
	# Sobre los muebles no: aviones y naves no suben hasta allí (corredor de vuelo).
	if spot.y > FLOOR_LEVEL or not definition.arena.grow(-SPAWN_AROUND).has_point(
			Vector2(spot.x, spot.z)) or ArenaRamps.any_covers(ramps, spot, SPAWN_AROUND) \
			or not _is_level(world, spot) or not _is_free(world, spot, spot.y):
		return false
	for index: int in 12:
		var away := Vector3(SPAWN_AROUND, 0.0, 0.0).rotated(Vector3.UP, TAU * index / 12)
		if not _is_level(world, spot + away) or world.raycast(spot + Vector3.UP * 1.2,
				spot + Vector3.UP * 1.2 + away).hit:
			return false
	return true


# Lugares de aparición al azar por toda la arena (RF-106), en el piso y la vereda. Si no
# entran todos, se juntan un poco.
static func _add_spawns(definition: TrackDefinition, world: SimWorld, ramps: Array,
		places: Array[Vector3], random: RandomNumberGenerator) -> void:
	var pool: Array[Vector3] = places.duplicate()
	for index: int in range(pool.size() - 1, 0, -1):
		var other: int = random.randi_range(0, index)
		var swap: Vector3 = pool[index]
		pool[index] = pool[other]
		pool[other] = swap
	for spacing: float in SPAWN_SPACINGS:
		for place: Vector3 in pool:
			if definition.spawns.size() >= SPAWN_COUNT:
				return
			var spot := Vector3(place.x, snappedf(place.y, 0.5), place.z)
			if definition.spawns.any(func(spawn: Transform3D) -> bool:
					return _flat(spawn.origin, spot) < spacing) \
					or not _can_spawn(definition, world, ramps, spot):
				continue
			var open: Array[Vector3] = []
			for index: int in 16:
				var option := Vector3.FORWARD.rotated(Vector3.UP, TAU * index / 16)
				if _free_ahead(world, spot, option, SPAWN_AHEAD) >= SPAWN_AHEAD:
					open.append(option)
			if not open.is_empty():
				var forward: Vector3 = open[random.randi_range(0, open.size() - 1)]
				definition.spawns.append(Transform3D(Basis.looking_at(forward, Vector3.UP), spot))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _random_spot(arena: Rect2, random: RandomNumberGenerator) -> Vector3:
	return Vector3(random.randf_range(arena.position.x, arena.end.x), 0.0,
			random.randf_range(arena.position.y, arena.end.y))


static func _add_capsules(definition: TrackDefinition, world: SimWorld, ramps: Array,
		cells: Dictionary[Vector2i, Array], random: RandomNumberGenerator) -> void:
	var heights: Array[float] = TrackBuilder.CAPSULE_HEIGHTS
	for airborne: bool in [false, true]:
		var wanted: int = AIR_CAPSULES if airborne else GROUND_CAPSULES
		var taken: SpotSet = SpotSet.new()
		for attempt: int in ATTEMPTS:
			if taken.count >= wanted:
				break
			var spot: Vector3 = _random_spot(definition.arena, random)
			var levels: Array = cells.get(_cell(definition.arena, spot), [])
			var height: float = heights[0]
			var floor_height: float = 0.0
			if airborne:
				height = heights[random.randi_range(1, heights.size() - 1)]
				# Sobre una vereda no queda espacio en la altura de abajo.
				if not levels.is_empty() and levels.min() > 4.0 and levels.min() <= FLOOR_LEVEL:
					height = maxf(height, heights[2])
				spot.y = height
			else:
				if levels.is_empty():
					continue
				floor_height = levels[random.randi_range(0, levels.size() - 1)]
				# La altura nominal del mueble, no la de su colisión.
				floor_height = snappedf(floor_height, 0.5)
				spot.y = floor_height + height
			if not taken.is_apart(spot, CAPSULE_SPACING) or world.overlap_sphere(
					spot + Vector3.UP * CapsuleScatter.FREE_LIFT, CapsuleScatter.FREE_RADIUS).hit:
				continue
			if not airborne and (ArenaRamps.any_covers(ramps, spot, CapsuleScatter.FREE_RADIUS)
					or not CapsuleScatter._has_floor(world, spot, height)):
				continue
			var type: CapsuleSpot.Type = CapsuleSpot.Type.REPAIR \
					if taken.count < roundi(wanted * REPAIR_SHARE) else CapsuleSpot.Type.POWERUP
			var capsule := CapsuleSpot.new(spot, type)
			capsule.airborne = airborne
			definition.capsules.append(capsule)
			taken.add(spot)


static func _add_movables(definition: TrackDefinition, world: SimWorld, ramps: Array,
		cells: Dictionary[Vector2i, Array], random: RandomNumberGenerator,
		kinds: Array[String]) -> void:
	if kinds.is_empty():
		return
	for attempt: int in ATTEMPTS:
		if definition.movables.size() >= MOVABLES:
			return
		var spot: Vector3 = _random_spot(definition.arena, random)
		var levels: Array = cells.get(_cell(definition.arena, spot), [])
		if levels.is_empty():
			continue
		spot.y = snappedf(levels[random.randi_range(0, levels.size() - 1)], 0.5)
		var id: String = kinds[definition.movables.size() % kinds.size()]
		var def: MovableDef = load("res://content/movables/%s.tres" % id) as MovableDef
		var radius: float = TrackMovables.footprint(def)
		var yaw: float = random.randf_range(-PI, PI)
		if ArenaRamps.any_covers(ramps, spot, radius + 6.0) \
				or not _is_clear(definition, spot, radius, def.size.y):
			continue
		var height: float = TrackMovables._floor_height(world, spot, radius)
		if is_nan(height) or world.overlap_sphere(
				Vector3(spot.x, height + radius + 0.3, spot.z), radius).hit:
			continue
		definition.movables.append(MovableSpot.new(def,
				Vector3(spot.x, height + def.size.y * 0.5, spot.z), Quaternion(Vector3.UP, yaw)))


static func _is_clear(definition: TrackDefinition, spot: Vector3, radius: float,
		height: float) -> bool:
	for spawn: Transform3D in definition.spawns:
		if _flat(spawn.origin, spot) < MOVABLE_SPAWN_CLEARANCE + radius:
			return false
	for capsule: CapsuleSpot in definition.capsules:
		var rise: float = capsule.position.y - spot.y
		if rise > -3.0 and rise < height + 3.0 \
				and _flat(capsule.position, spot) < TrackMovables.CAPSULE_CLEARANCE + radius:
			return false
	for other: MovableSpot in definition.movables:
		if absf(other.position.y - spot.y) < 12.0 and _flat(other.position, spot) \
				< radius + TrackMovables.footprint(other.def) + 0.4:
			return false
	return true


## Puntos ya elegidos, en celdas del tamaño de la separación.
class SpotSet:
	var count: int = 0
	var _cells: Dictionary[Vector2i, PackedVector2Array] = {}

	func is_apart(spot: Vector3, spacing: float) -> bool:
		var point := Vector2(spot.x, spot.z)
		var middle := Vector2i((point / spacing).floor())
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				for other: Vector2 in _cells.get(middle + Vector2i(x, z), PackedVector2Array()):
					if point.distance_to(other) < spacing:
						return false
		return true

	func add(spot: Vector3) -> void:
		var point := Vector2(spot.x, spot.z)
		var key := Vector2i((point / CAPSULE_SPACING).floor())
		var list: PackedVector2Array = _cells.get(key, PackedVector2Array())
		list.append(point)
		_cells[key] = list
		count += 1
