extends RefCounted
## Sortea el terreno sorpresa y arma sus colisiones. Usa su propio generador, sembrado con
## la semilla de la carrera: no altera ningún otro sorteo.

const Looks: GDScript = preload("res://content/tracks/terrain_looks.gd")
## Láminas planas.
const PUDDLE: SurfaceProperties = preload("res://content/tracks/surfaces/puddle.tres")
const MUD: SurfaceProperties = preload("res://content/tracks/surfaces/mud.tres")
const CARDBOARD: SurfaceProperties = preload("res://content/tracks/surfaces/cardboard.tres")
## Con volumen.
const MOUND: SurfaceProperties = preload("res://content/tracks/surfaces/mound.tres")
const CARDBOARD_RAMP: SurfaceProperties = \
		preload("res://content/tracks/surfaces/cardboard_ramp.tres")
const HARD: SurfaceProperties = preload("res://content/tracks/surfaces/hard.tres")

## La lámina va apenas sobre el piso: sin escalón.
const LIFT: float = 0.02
const BATTLE_COUNT: Vector2i = Vector2i(25, 35)
const RACE_COUNT: Vector2i = Vector2i(6, 10)
const ATTEMPTS: int = 4000
## Ningún tipo pasa de esta parte del total.
const MAX_SHARE: float = 0.35
## Intentos fallidos seguidos tras los que se deja de insistir con el tipo menos puesto.
const PATIENCE: int = 60
## Lomas: anillos (fracción del radio) y sectores de la colisión.
const MOUND_RINGS: Array[float] = [0.3, 0.55, 0.78, 1.0]
const MOUND_SECTORS: int = 16
const SOLID_DEPTH: float = 0.3
## Piezas de un montoncito (mínimo y cuántas variantes).
const LITTER_PIECES: Vector2i = Vector2i(7, 3)

## Arena: distancia a cualquier salida y separación entre piezas.
const SPAWN_CLEARANCE: float = 9.0
const ARENA_SPACING: float = 13.0
const ARENA_GAP: float = 2.0

## Pista: separación por el recorrido, carril libre y tramos vedados.
const ROAD_SPACING: float = 60.0
const FREE_LANE: float = 7.0
## La grilla llega 46 u detrás de la meta.
const BEFORE_START: float = 60.0
const AFTER_START: float = 80.0
const RAMP_APPROACH: float = 40.0
const RAMP_LANDING: float = 40.0
## Giro máximo (rad en TrackDefinition.BEND_WINDOW) en la pieza y justo antes.
const MAX_BEND: float = 0.35
const BEND_LOOKBACK: float = 40.0
## Lo que se mira a cada lado de la calzada para descartar puentes y bordes de mueble.
const BESIDE: float = 3.0


## ramps: (distancia del pie, largo) de cada rampa. elevated: func(offset) -> bool.
## ground: si lo van a pisar autos; si no, no se sortean los que mueven piezas sueltas.
static func generate(definition: TrackDefinition, world: SimWorld, ramps: Array[Vector2],
		elevated: Callable, race_seed: int, ground: bool = true) -> Array[TerrainPiece]:
	var random := RandomNumberGenerator.new()
	random.seed = hash([race_seed, "terrain"])
	var kinds: Array = Looks.of(definition.environment).keys()
	if not ground:
		kinds = kinds.filter(func(kind: int) -> bool: return kind not in Looks.LOOSE_KINDS)
	var arena: bool = definition.is_arena()
	var range_count: Vector2i = BATTLE_COUNT if arena else RACE_COUNT
	var wanted: int = random.randi_range(range_count.x, range_count.y)
	var most: int = maxi(1, floori(wanted * MAX_SHARE))
	var counts := PackedInt32Array()
	counts.resize(TerrainPiece.Kind.size())
	var pieces: Array[TerrainPiece] = []
	var offsets := PackedFloat32Array()
	var first: int = random.randi_range(0, kinds.size() - 1)
	var failures: int = 0
	for attempt: int in ATTEMPTS:
		if pieces.size() >= wanted:
			break
		var kind: TerrainPiece.Kind = _next_kind(kinds, counts, first + attempt / PATIENCE,
				most, failures)
		var size: float = random.randf_range(TerrainPiece.RADII[kind].x,
				TerrainPiece.RADII[kind].y)
		var yaw: int = random.randi_range(0, TerrainPiece.YAW_STEPS - 1)
		var probe: TerrainPiece = TerrainPiece.create(kind, Vector3.ZERO, yaw, size,
				random.randi_range(0, 255))
		var piece: TerrainPiece
		if arena:
			piece = _arena_piece(definition, world, random, pieces, probe)
		else:
			var offset: float = random.randf() * definition.length()
			piece = _road_piece(definition, world, random, pieces, offsets, ramps, elevated,
					offset, probe)
			if piece != null:
				offsets.append(offset)
		if piece == null:
			failures += 1
			continue
		failures = 0
		counts[kind] += 1
		pieces.append(piece)
	_trim(pieces, counts)
	return pieces


# El tipo con menos piezas; si no entra, tras PATIENCE fallos se prueba con otro.
static func _next_kind(kinds: Array, counts: PackedInt32Array, turn: int, most: int,
		failures: int) -> TerrainPiece.Kind:
	var least: int = TerrainPiece.MAX_PIECES
	for kind: int in kinds:
		least = mini(least, counts[kind])
	var limit: int = least if failures < PATIENCE else maxi(least, most - 1)
	for step: int in kinds.size():
		var kind: int = kinds[(turn + step) % kinds.size()]
		if counts[kind] <= limit:
			return kind as TerrainPiece.Kind
	return kinds[turn % kinds.size()] as TerrainPiece.Kind


# Si no entraron todas, quita del tipo que haya quedado pasado de su parte.
static func _trim(pieces: Array[TerrainPiece], counts: PackedInt32Array) -> void:
	var index: int = pieces.size() - 1
	while index >= 0:
		var kind: int = pieces[index].kind
		if counts[kind] > maxi(1, floori(pieces.size() * MAX_SHARE)) and counts[kind] > 1:
			counts[kind] -= 1
			pieces.remove_at(index)
			index = pieces.size() - 1
		else:
			index -= 1


## Colisiones: una lámina por charco, barro o cartón plano; lomas y cartones levantados,
## macizos convexos. Los montoncitos y las cajas son sueltos: ver loose().
static func create_bodies(pieces: Array[TerrainPiece]) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	for piece: TerrainPiece in pieces:
		match piece.kind:
			TerrainPiece.Kind.PUDDLE:
				root.add_child(_sheet(piece, PUDDLE))
			TerrainPiece.Kind.MUD:
				root.add_child(_sheet(piece, MUD))
			TerrainPiece.Kind.MOUND:
				root.add_child(_mound(piece))
			TerrainPiece.Kind.CARDBOARD:
				root.add_child(_wedge(piece) if piece.raised() else _sheet(piece, CARDBOARD))
	return root


static func _body(surface: SurfaceProperties, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.set_meta(SimWorld.SURFACE_META, surface)
	return body


static func _add_shape(body: StaticBody3D, shape: Shape3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)


static func _sheet(piece: TerrainPiece, surface: SurfaceProperties) -> StaticBody3D:
	var outline: PackedVector3Array = piece.outline()
	var center: Vector3 = piece.position + Vector3.UP * LIFT
	var faces := PackedVector3Array()
	for index: int in outline.size():
		faces.append_array(PackedVector3Array([center,
				outline[index] + Vector3.UP * LIFT,
				outline[(index + 1) % outline.size()] + Vector3.UP * LIFT]))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body: StaticBody3D = _body(surface, SimWorld.SOLID_MASK)
	_add_shape(body, shape)
	return body


static func _mound(piece: TerrainPiece) -> StaticBody3D:
	var body: StaticBody3D = _body(MOUND, SimWorld.SOFT_LAYER)
	var spokes: Array[PackedVector3Array] = []
	for sector: int in MOUND_SECTORS:
		var angle: float = TAU * sector / MOUND_SECTORS
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var spoke := PackedVector3Array()
		for ring: float in MOUND_RINGS:
			var dist: float = piece.edge(angle) * ring
			spoke.append(piece.position + out * dist
					+ Vector3.UP * (LIFT + piece.mound_height_at(angle, dist)))
		spokes.append(spoke)
	var top: Vector3 = piece.position + Vector3.UP * (LIFT + piece.mound_height())
	for sector: int in MOUND_SECTORS:
		var near: PackedVector3Array = spokes[sector]
		var far: PackedVector3Array = spokes[(sector + 1) % MOUND_SECTORS]
		_add_prism(body, piece.position.y, [top, near[0], far[0]])
		for ring: int in MOUND_RINGS.size() - 1:
			_add_prism(body, piece.position.y, [near[ring], near[ring + 1], far[ring + 1]])
			_add_prism(body, piece.position.y, [near[ring], far[ring + 1], far[ring]])
	return body


# Prisma macizo bajo un triángulo de la superficie.
static func _add_prism(body: StaticBody3D, floor_y: float, top: Array[Vector3]) -> void:
	var points := PackedVector3Array()
	for point: Vector3 in top:
		points.append(point)
		points.append(Vector3(point.x, floor_y - SOLID_DEPTH, point.z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add_shape(body, shape)


# Sube desde el borde bajo hasta el labio y baja en bisel por el otro lado y los costados.
static func _wedge(piece: TerrainPiece) -> StaticBody3D:
	var body: StaticBody3D = _body(CARDBOARD_RAMP, SimWorld.SOFT_LAYER)
	var points: PackedVector3Array = piece.outline()
	for index: int in points.size():
		points[index] += Vector3.UP * LIFT
	points.append_array(wedge_lip(piece))
	for corner: Vector3 in piece.outline():
		points.append(corner + Vector3.DOWN * SOLID_DEPTH)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add_shape(body, shape)
	return body


## Los dos extremos del labio levantado de un cartón.
static func wedge_lip(piece: TerrainPiece) -> PackedVector3Array:
	var chamfer: float = TerrainPiece.CARDBOARD_CHAMFER
	var at: Vector3 = piece.position + piece.forward() * (piece.radius - chamfer) \
			+ Vector3.UP * (LIFT + TerrainPiece.CARDBOARD_LIP)
	var across: Vector3 = piece.forward().cross(Vector3.UP) * (piece.half_width() - chamfer)
	return PackedVector3Array([at + across, at - across])


## Sueltos de los montoncitos y las cajas, solo a partir de las piezas: cliente y servidor
## arman la misma lista, sin consultar la física.
static func loose(pieces: Array[TerrainPiece], environment: String) -> Array[MovableSpot]:
	var spots: Array[MovableSpot] = []
	var looks: Array = Looks.of(environment).get(TerrainPiece.Kind.LITTER, [])
	for piece: TerrainPiece in pieces:
		if piece.kind == TerrainPiece.Kind.BOX:
			var names: Array[String] = ["box_s", "box_m", "box_l"]
			var span: Vector2 = TerrainPiece.RADII[TerrainPiece.Kind.BOX]
			var choice: int = clampi(int((piece.radius - span.x) / (span.y - span.x) * 3.0),
					0, 2)
			spots.append(_spot(names[choice], piece.position, piece.yaw()))
		elif piece.kind == TerrainPiece.Kind.LITTER and not looks.is_empty():
			var count: int = LITTER_PIECES.x + piece.variant % LITTER_PIECES.y
			for index: int in count:
				# Espiral de girasol: repartidas sin encimarse.
				var angle: float = piece.yaw() + index * 2.39996
				var dist: float = piece.radius * sqrt((index + 0.5) / count)
				var at: Vector3 = piece.position + Vector3(cos(angle), 0.0, sin(angle)) * dist
				spots.append(_spot(looks[(piece.variant + index) % looks.size()], at,
						angle * 1.7))
	return spots


static func _spot(id: String, floor_at: Vector3, turn: float) -> MovableSpot:
	var def: MovableDef = load("res://content/movables/%s.tres" % id) as MovableDef
	return MovableSpot.new(def, floor_at + Vector3.UP * (def.size.y * 0.5 + LIFT),
			Quaternion(Vector3.UP, turn))


static func _arena_piece(definition: TrackDefinition, world: SimWorld,
		random: RandomNumberGenerator, pieces: Array[TerrainPiece],
		probe: TerrainPiece) -> TerrainPiece:
	if definition.reachable.is_empty():
		return null
	var place: Vector3 = definition.reachable[random.randi_range(0,
			definition.reachable.size() - 1)]
	place += Vector3(random.randf_range(-3.0, 3.0), 0.0, random.randf_range(-3.0, 3.0))
	var size: float = probe.reach()
	if not definition.arena.grow(-size - 2.0).has_point(Vector2(place.x, place.z)):
		return null
	for spawn: Transform3D in definition.spawns:
		if _flat(spawn.origin, place) < SPAWN_CLEARANCE + size:
			return null
	for other: TerrainPiece in pieces:
		if _flat(other.position, place) < maxf(ARENA_SPACING,
				other.reach() + size + ARENA_GAP):
			return null
	return _settle(definition, world, probe, place)


static func _road_piece(definition: TrackDefinition, world: SimWorld,
		random: RandomNumberGenerator, pieces: Array[TerrainPiece], offsets: PackedFloat32Array,
		ramps: Array[Vector2], elevated: Callable, offset: float,
		probe: TerrainPiece) -> TerrainPiece:
	var half: float = definition.half_width
	var cardboard: bool = probe.kind == TerrainPiece.Kind.CARDBOARD
	# El cartón va a lo largo de la calzada, con el lado bajo hacia quien llega.
	if cardboard:
		var ahead: Vector3 = definition.direction_at(offset)
		probe.yaw_step = posmod(roundi(atan2(ahead.z, ahead.x) / TAU * TerrainPiece.YAW_STEPS),
				TerrainPiece.YAW_STEPS)
	var size: float = probe.radius
	var across: float = probe.half_width() if cardboard else size
	# Dentro de la calzada y con un carril de FREE_LANE libre a un costado.
	var high: float = half - across
	var low: float = maxf(0.0, across + FREE_LANE - half)
	var lateral: float = random.randf_range(low, maxf(low, high)) \
			* (1.0 if random.randf() < 0.5 else -1.0)
	if low > high or offset < AFTER_START + size \
			or offset > definition.length() - BEFORE_START - size:
		return null
	for other: float in offsets:
		if absf(definition.offset_delta(other, offset)) < ROAD_SPACING:
			return null
	for ramp: Vector2 in ramps:
		var past: float = definition.offset_delta(ramp.x, offset)
		if past > -RAMP_APPROACH - size and past < ramp.y + RAMP_LANDING + size:
			return null
	# Lo que hace saltar pide además recta para caer.
	var jumps: bool = probe.kind == TerrainPiece.Kind.MOUND or probe.raised()
	var back: float = -BEND_LOOKBACK - size
	while back <= size + (RAMP_LANDING if jumps else 0.0):
		if definition.bend_at(offset + back) > MAX_BEND \
				or (back > size and elevated.call(offset + back)):
			return null
		back += 8.0
	var height: float = definition.point_at(offset).y
	for along: float in [-size, 0.0, size]:
		var at: float = offset + along
		if elevated.call(at) or absf(definition.point_at(at).y - height) > 0.02:
			return null
		for side: float in [-1.0, 1.0]:
			var from: Vector3 = definition.point_at(at) \
					+ definition.side_at(at) * side * (half + BESIDE) + Vector3.UP * 1.5
			var hit: SimHit = world.raycast(from, from + Vector3.DOWN * 3.0)
			# Con muros en el borde de la calzada no hay nada al costado que mirar.
			if not hit.hit and definition.corridor_half_width > half:
				return null
	var place: Vector3 = definition.point_at(offset) + definition.side_at(offset) * lateral
	for other: TerrainPiece in pieces:
		if _flat(other.position, place) < other.reach() + probe.reach() + 4.0:
			return null
	var piece: TerrainPiece = _settle(definition, world, probe, place)
	return piece if piece != null and absf(piece.position.y - height) < 0.1 else null


# La apoya sobre un piso duro y plano, lejos de paredes, sueltos y cápsulas; null si no.
static func _settle(definition: TrackDefinition, world: SimWorld, probe: TerrainPiece,
		place: Vector3) -> TerrainPiece:
	var size: float = probe.reach()
	for spot: MovableSpot in definition.movables:
		var reach: float = size + 1.0 + (spot.radius if spot.def.shape == MovableDef.Shape.SPHERE
				else Vector2(spot.def.size.x, spot.def.size.z).length() * 0.5)
		if absf(spot.position.y - place.y) < 6.0 and _flat(spot.position, place) < reach:
			return null
	for capsule: CapsuleSpot in definition.capsules:
		if not capsule.airborne and absf(capsule.position.y - place.y) < 4.0 \
				and _flat(capsule.position, place) < size + 1.5:
			return null
	var center: SimHit = world.raycast(place + Vector3.UP * 2.0, place + Vector3.DOWN * 2.0)
	if not _is_floor(center):
		return null
	var floor_at: Vector3 = center.position
	# Anillos dentro y alrededor: el mismo piso, sin rampas, bordes ni otras superficies.
	for ring: Vector2 in [Vector2(0.5, 6), Vector2(1.0, 12)]:
		var reach: float = size * ring.x + (0.6 if ring.x == 1.0 else 0.0)
		for index: int in int(ring.y):
			var away := Vector3(reach, 0.0, 0.0).rotated(Vector3.UP, TAU * index / ring.y)
			var hit: SimHit = world.raycast(floor_at + away + Vector3.UP * 2.0,
					floor_at + away + Vector3.DOWN * 1.0)
			if not _is_floor(hit) or absf(hit.position.y - floor_at.y) > 0.02:
				return null
	# Paredes, patas y muebles: rayos a ras desde el centro y el volumen de encima.
	var low: Vector3 = floor_at + Vector3.UP * 0.3
	for index: int in 16:
		var away := Vector3(size + 1.0, 0.0, 0.0).rotated(Vector3.UP, TAU * index / 16)
		if world.raycast(low, low + away).hit:
			return null
	if world.overlap_sphere(floor_at + Vector3.UP * (size + 0.2), size).hit:
		return null
	return TerrainPiece.create(probe.kind, floor_at, probe.yaw_step, probe.radius,
			probe.variant)


static func _is_floor(hit: SimHit) -> bool:
	return hit.hit and hit.normal.y > 0.999 and (hit.surface == null or hit.surface == HARD)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
