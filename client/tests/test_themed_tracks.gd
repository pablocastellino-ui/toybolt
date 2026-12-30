extends "res://tests/base_test.gd"
## Pistas temáticas (definidas por datos): modelos, escenario, sueltos y escena horneada.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const ThemedTrack: GDScript = preload("res://content/tracks/theme/themed_track.gd")
const TrackMovables: GDScript = preload("res://content/tracks/theme/track_movables.gd")
const Materials: GDScript = preload("res://presentation/theme_materials.gd")
const JumpModels: GDScript = preload("res://tests/jump_models.gd")
const MovableModels: GDScript = preload("res://presentation/movable_models.gd")

var _node: ThemedTrack
var _id: String
var _meshes: Dictionary


func after_each() -> void:
	if _node != null:
		_node.free()


func _themed() -> Array[String]:
	var result: Array[String] = []
	for id: String in shard(TrackRegistry.ids()):
		if FileAccess.file_exists(ThemedTrack.data_path(id)):
			result.append(id)
	return result


func _load(id: String) -> void:
	after_each()
	_id = id
	_node = TrackRegistry.scene(id).instantiate() as ThemedTrack
	(Engine.get_main_loop() as SceneTree).root.add_child(_node)
	_node.build()
	_node.definition.prepare()


## El modelo de cada suelto mide lo mismo que su colisión y tiene el origen en el centro.
func test_loose_models_match_their_collision() -> void:
	for id: String in _themed():
		_load(id)
		_meshes = Materials.new().load_meshes(ThemedTrack.model_path(id))
		var seen: Dictionary = {}
		for zone_kinds: Array in _node.data["loose"]["kinds"].values():
			for kind: String in zone_kinds:
				seen[kind] = true
		for kind: String in seen:
			var def: MovableDef = load("res://content/movables/%s.tres" % kind)
			var mesh: Mesh = _meshes.get("loose_" + kind)
			# Los tipos de la Cocina ya tienen su malla en MovableModels.
			if mesh == null:
				assert_true(MovableModels.new().mesh_for(StringName(kind), def.size) != null,
						"%s: sin modelo de %s" % [id, kind])
				continue
			var box: AABB = mesh.get_aabb()
			var size: Vector3 = def.size
			if def.shape != MovableDef.Shape.BOX:
				size.z = size.x
			for axis: int in 3:
				assert_near(box.size[axis], size[axis], 0.05, "%s: medida de %s" % [id, kind])
				assert_near(box.get_center()[axis], 0.0, 0.05, "%s: centro de %s" % [id, kind])


func test_jump_models_match_their_collision() -> void:
	for id: String in _themed():
		_load(id)
		_meshes = Materials.new().load_meshes(ThemedTrack.model_path(id))
		for jump: Dictionary in _node.jumps:
			var mesh: Mesh = _meshes.get("jump_%s" % jump["model"])
			assert_true(mesh != null, "%s: falta el modelo del salto %s" % [id, jump["model"]])
			if mesh != null:
				JumpModels.check(self, jump, mesh, [mesh] as Array[Mesh])


## Las colisiones de los objetos grandes quedan fuera de la calzada y de sus costados.
func test_big_objects_stay_off_the_road() -> void:
	for id: String in _themed():
		_load(id)
		var samples := PackedVector3Array()
		var offset: float = 0.0
		while offset < _node.definition.length():
			samples.append(_node.definition.point_at(offset))
			offset += 3.0
		var margin: float = _node.definition.half_width + 4.0
		for item: Dictionary in _node.data["objects"]:
			var place: Transform3D = ThemedTrack.object_transform(item)
			var solids: Array[AABB] = []
			for box: Array in item.get("boxes", []):
				var size := Vector3(box[3], box[4], box[5])
				solids.append(AABB(Vector3(box[0], box[1], box[2]) - size * 0.5, size))
			for cylinder: Array in item.get("cylinders", []):
				var size := Vector3(cylinder[3] * 2.0, cylinder[4], cylinder[3] * 2.0)
				solids.append(AABB(Vector3(cylinder[0], cylinder[1], cylinder[2]) - size * 0.5,
						size))
			var nearest: float = INF
			for solid: AABB in solids:
				var world_box: AABB = place * solid
				for point: Vector3 in samples:
					# Solo cuenta lo que está a la altura de quien pasa, aviones incluidos.
					if world_box.end.y < point.y - 1.0 or world_box.position.y > point.y + 20.0:
						continue
					var local: Vector3 = place.affine_inverse() * point
					var gap := Vector2(maxf(maxf(solid.position.x - local.x,
							local.x - solid.end.x), 0.0), maxf(maxf(solid.position.z - local.z,
							local.z - solid.end.z), 0.0))
					nearest = minf(nearest, gap.length() * place.basis.get_scale().x)
			assert_true(nearest > margin, "%s: %s a %.1f del eje" % [id, item["model"], nearest])


## Los sueltos están apoyados y dejan libre el centro de la calzada.
func test_loose_rest_on_the_ground_and_leave_room() -> void:
	for id: String in _themed():
		_load(id)
		var track: TrackDefinition = _node.definition
		var world: SimWorld = _node.create_world()
		assert_true(track.movables.size() >= 90, "%s: %d sueltos" % [id, track.movables.size()])
		for spot: MovableSpot in track.movables:
			var bottom: float = spot.position.y - spot.def.size.y * 0.5
			var hit: SimHit = world.raycast(spot.position,
					spot.position + Vector3.DOWN * (spot.def.size.y + 1.0))
			assert_true(hit.hit and absf(hit.position.y - bottom) < 0.15,
					"%s: %s sin apoyo en %s" % [id, spot.def.id, spot.position])
			var offset: float = track.closest_offset(spot.position)
			var across: float = (spot.position - track.point_at(offset)).dot(track.side_at(offset))
			assert_true(absf(across) - TrackMovables.footprint(spot.def) > 1.5,
					"%s: %s tapa el centro en %.0f" % [id, spot.def.id, offset])


func test_baked_scene_has_only_visuals_and_keeps_collisions() -> void:
	for id: String in _themed():
		_load(id)
		assert_true(ResourceLoader.exists(ThemedTrack.baked_path(id)), "%s: sin hornear" % id)
		var bodies: Array[Node] = _node.find_children("*", "StaticBody3D", false, false)
		_node.add_lighting()
		assert_equal(_node.find_children("*", "StaticBody3D", false, false), bodies,
				"%s: colisiones" % id)
		var scene: Node = _node.get_node_or_null("Baked")
		assert_true(scene != null, "%s: no se agregó la escena horneada" % id)
		if scene == null:
			continue
		var lightmaps: Array[Node] = scene.find_children("*", "LightmapGI")
		assert_true(lightmaps.size() == 1
				and (lightmaps[0] as LightmapGI).light_data != null, "%s: sin mapa de luz" % id)
		for node: Node in scene.find_children("*", "", true, false):
			assert_true(not node is CollisionObject3D and not node is CollisionShape3D
					and node.get_script() == null, "%s: %s no es solo visual" % [id, node.name])
		_check_probes(id, scene)


# Fuera de una sonda, los autos reflejan un cielo genérico y la pintura se ve lavada.
func _check_probes(id: String, scene: Node) -> void:
	var zones: Array[AABB] = []
	for node: Node in scene.find_children("*", "ReflectionProbe", true, false):
		var probe := node as ReflectionProbe
		zones.append(AABB(probe.position - probe.size * 0.5, probe.size))
		assert_equal(probe.cull_mask, TrackBuilder.REFLECTION_PROBE_LAYER,
				"%s: la sonda captura autos o guía" % id)
	var offset: float = 0.0
	while offset < _node.definition.length():
		var spot: Vector3 = _node.definition.point_at(offset) + Vector3.UP
		assert_true(zones.any(func(zone: AABB) -> bool: return zone.has_point(spot)),
				"%s: sin reflejos en %s" % [id, spot])
		offset += 10.0
