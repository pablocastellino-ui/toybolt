extends "res://tests/base_test.gd"
## Arenas del modo batalla (RF-101, RF-102, RF-105): datos, repartos, conectividad, rampas y
## escena horneada.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const ArenaScatter: GDScript = preload("res://content/tracks/arena_scatter.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")
const ThemedTrack: GDScript = preload("res://content/tracks/theme/themed_track.gd")
const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")

const CAR_RADIUS: float = 1.1

var _node: TrackBuilder


func after_each() -> void:
	if _node != null:
		_node.free()
		_node = null


func test_registry() -> void:
	var arenas: Array[String] = TrackRegistry.arenas()
	assert_equal(arenas.size(), 12, "arenas")
	assert_equal(TrackRegistry.ARENA_SUFFIX, "_arena", "sufijo")
	for id: String in arenas:
		var environment: String = TrackRegistry.environment(id)
		assert_equal(TrackRegistry.arena_of(environment), id, "arena_of")
		assert_true(TrackRegistry.is_arena(id), id)
		assert_equal(TrackRegistry.title(id), TrackRegistry.ENVIRONMENTS[environment], id)
		assert_true(not TrackRegistry.has(id) and not TrackRegistry.ids().has(id)
				and not TrackRegistry.playable().has(id)
				and not TrackRegistry.layouts(environment).has(id), "%s entre las pistas" % id)
	assert_true(not TrackRegistry.is_arena("kitchen"), "una pista no es arena")


func test_arenas() -> void:
	for id: String in shard(TrackRegistry.arenas()):
		after_each()
		_node = TrackRegistry.scene(id).instantiate() as TrackBuilder
		(Engine.get_main_loop() as SceneTree).root.add_child(_node)
		var track: TrackDefinition = _node.build()
		var world: SimWorld = _node.create_world()
		var ramps: Array = _ramps()
		_check_definition(id, track)
		_check_spawns(id, track, world)
		_check_capsules(id, track, world)
		_check_movables(id, track)
		_check_connectivity(id, track, world)
		_check_ramps(id, ramps, world)
		_check_scene(id)


func _ramps() -> Array:
	var data: Dictionary = _node.get("arena_data") if _node.get_script() == Kitchen \
			else _node.get("data")
	return data["ramps"]


func _check_definition(id: String, track: TrackDefinition) -> void:
	assert_true(track.is_arena() and track.arena.size.x > 500.0 and track.arena.size.y > 400.0,
			"%s: arena %s" % [id, track.arena])
	assert_true(track.fall_depth == INF, "%s: fall_depth" % id)
	assert_equal(track.checkpoints, PackedFloat32Array([0.0]), "%s: controles" % id)
	assert_true(track.point_at(0.0).distance_to(track.point_at(track.length())) < 0.1,
			"%s: curva abierta" % id)
	var offset: float = 0.0
	while offset < track.length():
		var point: Vector3 = track.point_at(offset)
		assert_true(absf(point.y) < 0.01 and _inside(track, point), "%s: curva %s" % [id, point])
		offset += 40.0


func _inside(track: TrackDefinition, point: Vector3) -> bool:
	return track.arena.grow(0.01).has_point(Vector2(point.x, point.z))


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _floor_at(world: SimWorld, point: Vector3, expected: float) -> bool:
	var from := Vector3(point.x, expected + 1.0, point.z)
	var hit: SimHit = world.raycast(from, from + Vector3.DOWN * 2.0)
	return hit.hit and absf(hit.position.y - expected) < 0.5


func _check_spawns(id: String, track: TrackDefinition, world: SimWorld) -> void:
	assert_equal(track.spawns.size(), 48, "%s: salidas" % id)
	for index: int in track.spawns.size():
		var spawn: Transform3D = track.spawns[index]
		var origin: Vector3 = spawn.origin
		assert_true(_inside(track, origin) and origin.y < 8.0 and _floor_at(world, origin, origin.y), "%s: salida sin piso %s" % [id, origin])
		for other: int in index:
			assert_true(_flat(origin, track.spawns[other].origin) >= 30.0,
					"%s: salidas %d y %d juntas" % [id, other, index])
		var eye: Vector3 = origin + Vector3.UP * 1.5
		assert_true(not world.sweep_sphere(eye, -spawn.basis.z * 25.0, CAR_RADIUS).hit,
				"%s: salida %d sin frente libre" % [id, index])
		for along: int in range(5, 26, 5):
			assert_true(_floor_at(world, origin - spawn.basis.z * along, origin.y),
					"%s: salida %d sin piso adelante" % [id, index])
		for turn: int in 8:
			var away := Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, TAU * turn / 8)
			assert_true(not world.raycast(eye, eye + away).hit,
					"%s: salida %d encajonada" % [id, index])


func _check_capsules(id: String, track: TrackDefinition, world: SimWorld) -> void:
	var by_class: Array[Array] = [[], []]
	var repairs: Array[int] = [0, 0]
	var raised: int = 0
	for spot: CapsuleSpot in track.capsules:
		var kind: int = int(spot.airborne)
		var point: Vector3 = spot.position
		assert_true(_inside(track, point), "%s: cápsula afuera %s" % [id, point])
		assert_true(not world.overlap_sphere(point + Vector3.UP * 0.6, 1.0).hit,
				"%s: cápsula dentro de un sólido %s" % [id, point])
		if spot.airborne:
			assert_true(TrackBuilder.CAPSULE_HEIGHTS.slice(1).has(point.y),
					"%s: altura %s" % [id, point])
		else:
			var floor_height: float = point.y - TrackBuilder.CAPSULE_HEIGHTS[0]
			assert_true(_floor_at(world, point, floor_height), "%s: sin piso %s" % [id, point])
			raised += int(floor_height > 4.0)
		for other: Vector3 in by_class[kind]:
			if _flat(point, other) < 14.0:
				assert_true(false, "%s: cápsulas juntas %s y %s" % [id, point, other])
		by_class[kind].append(point)
		repairs[kind] += int(spot.type == CapsuleSpot.Type.REPAIR)
	assert_true(by_class[0].size() >= 240, "%s: %d en el suelo" % [id, by_class[0].size()])
	assert_true(by_class[1].size() >= 160, "%s: %d en el aire" % [id, by_class[1].size()])
	for kind: int in 2:
		assert_near(float(repairs[kind]) / by_class[kind].size(), 0.1, 0.02,
				"%s: reparaciones" % id)
	assert_true(raised > 0, "%s: sin cápsulas en niveles elevados" % id)


func _check_movables(id: String, track: TrackDefinition) -> void:
	assert_true(track.movables.size() >= 100 and track.movables.size() <= 160,
			"%s: %d sueltos" % [id, track.movables.size()])
	for spot: MovableSpot in track.movables:
		assert_true(_inside(track, spot.position), "%s: suelto afuera" % id)
		for spawn: Transform3D in track.spawns:
			assert_true(_flat(spot.position, spawn.origin) >= 8.0,
					"%s: suelto en una salida %s" % [id, spot.position])


## Desde la primera salida se llega a todas las demás y a las cápsulas de suelo.
func _check_connectivity(id: String, track: TrackDefinition, world: SimWorld) -> void:
	var cells: Dictionary[Vector2i, Array] = {}
	for place: Vector3 in ArenaScatter.flood(world, track.arena, track.spawns[0].origin):
		var key := Vector2i((Vector2(place.x, place.z) / ArenaScatter.CELL).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(place)
	var targets := PackedVector3Array()
	for spawn: Transform3D in track.spawns:
		targets.append(spawn.origin)
	for spot: CapsuleSpot in track.capsules:
		if not spot.airborne:
			targets.append(spot.position + Vector3.DOWN * TrackBuilder.CAPSULE_HEIGHTS[0])
	var lost := PackedVector3Array()
	for target: Vector3 in targets:
		var middle := Vector2i((Vector2(target.x, target.z) / ArenaScatter.CELL).floor())
		var found: bool = false
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				for place: Vector3 in cells.get(middle + Vector2i(x, z), []):
					found = found or absf(place.y - target.y) < 2.5
		if not found:
			lost.append(target)
	assert_true(lost.is_empty(), "%s: inalcanzables %s" % [id, lost.slice(0, 5)])


## Pendiente suave y sin escalón al pie ni arriba.
func _check_ramps(id: String, ramps: Array, world: SimWorld) -> void:
	if id == "sidewalk_arena":
		var kerb: int = ramps.filter(func(ramp: Dictionary) -> bool:
			return ramp["to"][1] == 6 and ramp["half"] >= 12).size()
		assert_true(kerb >= 5, "%s: %d rampas en el cordón" % [id, kerb])
	for ramp: Dictionary in ramps:
		var from: Vector3 = ArenaRamps.point(ramp["from"])
		var to: Vector3 = ArenaRamps.point(ramp["to"])
		var run: float = _flat(from, to)
		assert_true((to.y - from.y) / run <= tan(deg_to_rad(17.0)), "%s: pendiente %s" % [id, ramp])
		var along := Vector3(to.x - from.x, 0.0, to.z - from.z) / run
		var at: float = -3.0
		while at <= run + 3.0:
			var expected: float = lerpf(from.y, to.y, clampf(at / run, 0.0, 1.0))
			var spot: Vector3 = from + along * at
			spot.y = expected + 1.0
			var hit: SimHit = world.raycast(spot, spot + Vector3.DOWN * 2.0)
			assert_true(hit.hit and absf(hit.position.y - expected) < 0.1,
					"%s: escalón en %s" % [id, spot])
			at += 1.0


func _check_scene(id: String) -> void:
	var path: String = Kitchen.baked_path(id) if id == "kitchen_arena" \
			else ThemedTrack.baked_path(id)
	assert_true(ResourceLoader.exists(path), "%s: sin hornear" % id)
	_node.add_lighting()
	assert_true(_node.find_child("TrackGuide", true, false) == null, "%s: con guía" % id)
	var baked: Array[Node] = _node.find_children("*", "LightmapGI", true, false)
	assert_true(baked.size() == 1 and (baked[0] as LightmapGI).light_data != null,
			"%s: sin mapa de luz" % id)
	if baked.is_empty():
		return
	for node: Node in baked[0].get_parent().find_children("*", "", true, false):
		var label: String = node.name
		assert_true(not label.begins_with("tablero_") and not label.begins_with("jump_")
				and not label.begins_with("support_"), "%s: %s en la arena" % [id, label])
