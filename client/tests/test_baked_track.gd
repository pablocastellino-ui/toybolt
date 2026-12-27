extends "res://tests/base_test.gd"
## Escena horneada de la Cocina (tools/bake_track.ps1): solo visual, y no toca las colisiones.

const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Props: GDScript = preload("res://content/tracks/kitchen/kitchen_props.gd")
const Dressing: GDScript = preload("res://tools/kitchen_dressing.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")


func test_baked_scene_has_only_visuals() -> void:
	assert_true(ResourceLoader.exists(Kitchen.BAKED_SCENE), "falta la escena horneada")
	var scene: Node = (load(Kitchen.BAKED_SCENE) as PackedScene).instantiate()
	var lightmaps: Array[Node] = scene.find_children("*", "LightmapGI")
	assert_equal(lightmaps.size(), 1, "LightmapGI")
	assert_true(not lightmaps.is_empty() and (lightmaps[0] as LightmapGI).light_data != null,
			"la escena no está horneada")
	var nodes: Array[Node] = [scene]
	nodes.append_array(scene.find_children("*", "", true, false))
	for node: Node in nodes:
		assert_true(not node is CollisionObject3D and not node is CollisionShape3D,
				"cuerpo físico: %s" % node.name)
		assert_true(node.get_script() == null, "script en %s" % node.name)
	scene.free()


func test_lighting_keeps_collisions() -> void:
	var track: Kitchen = (load("res://content/tracks/kitchen/kitchen.tscn")
			as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(track)
	track.build()
	var bodies: Array[Node] = track.find_children("*", "StaticBody3D", false, false)
	track.add_lighting()
	assert_true(not bodies.is_empty(), "sin colisiones")
	assert_equal(track.find_children("*", "StaticBody3D", false, false), bodies, "colisiones")
	assert_true(track.has_node("KitchenBaked"), "no se agregó la escena horneada")
	# Solo queda la guía virtual, que no se hornea.
	var meshes: Array[Node] = track.find_children("*", "GeometryInstance3D", false, false)
	assert_equal(meshes, [track.get_node("TrackGuide")] as Array[Node], "mallas armadas por código")
	track.free()


## Las medidas de los saltos están en kitchen_road.gd y en build_jumps.py: lo que se ve tiene
## que coincidir con lo que se pisa.
func test_jump_models_match_their_collision() -> void:
	var models: Dictionary[String, Mesh] = Dressing.load_meshes(Dressing.MODELS)
	var jumps: int = 0
	for ramp: Dictionary in Road.RAMPS:
		if not ramp.has("gap"):
			continue
		jumps += 1
		var mesh: Mesh = models["jump_%s" % ramp["model"]]
		# El salto con agua se compone de las rampas, la lámina y la fuente, con un mismo origen.
		var vertices := PackedVector3Array()
		for prefix: String in ["jump_%s", "ReflectionPlane_%s", "WaterBasin_%s"]:
			var part: Mesh = models.get(prefix % ramp["model"])
			if part == null:
				continue
			for surface: int in part.get_surface_count():
				vertices.append_array(part.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
		assert_near(mesh.get_aabb().end.x, TrackBuilder.ramp_span(ramp), 0.1,
				"largo de %s" % ramp["model"])
		var parts: Array[PackedVector2Array] = TrackBuilder.jump_profile(ramp)
		for part: PackedVector2Array in [parts[0], parts[2]]:
			# Los extremos están biselados.
			for point: Vector2 in part.slice(1, -1):
				var top: float = -INF
				for vertex: Vector3 in vertices:
					if absf(vertex.x - point.x) < 0.05 and absf(vertex.z) < 1.0:
						top = maxf(top, vertex.y)
				assert_near(top, maxf(point.y, 0.03), 0.02,
						"%s a %.1f del pie" % [ramp["model"], point.x])
		for point: Vector2 in parts[1].slice(0, 2):
			var top: float = -INF
			for vertex: Vector3 in vertices:
				if absf(vertex.x - (parts[1][0].x + parts[1][1].x) * 0.5) < 1.0 \
						and absf(vertex.z) < 6.0:
					top = maxf(top, vertex.y)
			assert_near(top, point.y, 0.1, "objeto bajo %s" % ramp["model"])
	assert_equal(jumps, 3, "saltos")


func test_big_props_stay_off_the_road() -> void:
	var track: Kitchen = (load("res://content/tracks/kitchen/kitchen.tscn")
			as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(track)
	var definition: TrackDefinition = track.build()
	for data: Array in Props.GIANTS:
		var half: Vector3 = data[3]
		assert_true(Road.clearance(definition, data[1]) > Road.SHOULDER + maxf(half.x, half.z) + 5.0,
				"%s cerca de la calzada" % data[0])
	track.free()


func assert_near(actual: float, expected: float, margin: float, message: String) -> void:
	assert_true(absf(actual - expected) <= margin, "%s: %.3f, se esperaba %.3f"
			% [message, actual, expected])
