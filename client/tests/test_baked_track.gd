extends "res://tests/base_test.gd"
## Escena horneada de la Cocina (tools/bake_track.ps1): solo visual, y no toca las colisiones.

const JumpModels: GDScript = preload("res://tests/jump_models.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Layouts: GDScript = preload("res://content/tracks/kitchen/kitchen_layouts.gd")
const Props: GDScript = preload("res://content/tracks/kitchen/kitchen_props.gd")
const Dressing: GDScript = preload("res://tools/kitchen_dressing.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")


func test_baked_scene_has_only_visuals() -> void:
	for id: String in TrackRegistry.layouts("kitchen"):
		_check_baked(id)


func _check_baked(id: String) -> void:
	assert_true(ResourceLoader.exists(Kitchen.baked_path(id)), "%s: falta la escena horneada" % id)
	var scene: Node = (load(Kitchen.baked_path(id)) as PackedScene).instantiate()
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
	for id: String in TrackRegistry.layouts("kitchen"):
		_check_lighting(id)


func _check_lighting(id: String) -> void:
	var track: Kitchen = TrackRegistry.scene(id).instantiate()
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


## Fuera de una sonda, los autos reflejan un cielo genérico y la pintura se ve lavada.
func test_reflection_probes_cover_the_track() -> void:
	for id: String in TrackRegistry.layouts("kitchen"):
		_check_probes(id)


func _check_probes(id: String) -> void:
	var scene: Node = (load(Kitchen.baked_path(id)) as PackedScene).instantiate()
	var zones: Array[AABB] = []
	for node: Node in scene.find_children("*", "ReflectionProbe"):
		var probe := node as ReflectionProbe
		zones.append(AABB(probe.position - probe.size * 0.5, probe.size))
		assert_equal(probe.cull_mask, TrackBuilder.REFLECTION_PROBE_LAYER,
				"%s: la sonda captura autos o guía" % id)
	assert_true(scene.has_node(^"Techo"), "%s: sin techo" % id)
	scene.free()
	var track: Kitchen = TrackRegistry.scene(id).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(track)
	var definition: TrackDefinition = track.build()
	var offset: float = 0.0
	while offset < definition.length():
		var spot: Vector3 = definition.point_at(offset) + Vector3.UP
		assert_true(zones.any(func(zone: AABB) -> bool: return zone.has_point(spot)),
				"%s: sin reflejos en %s" % [id, spot])
		offset += 10.0
	track.free()


## Las medidas de los saltos están en kitchen_road.gd y en build_jumps.py: lo que se ve tiene
## que coincidir con lo que se pisa.
func test_jump_models_match_their_collision() -> void:
	var models: Dictionary[String, Mesh] = Dressing.load_meshes(Dressing.MODELS)
	for id: String in TrackRegistry.layouts("kitchen"):
		_check_jumps(id, models, 3 if id == "kitchen" else 2)


func _check_jumps(id: String, models: Dictionary[String, Mesh], expected: int) -> void:
	var jumps: int = 0
	for ramp: Dictionary in Layouts.of(id)["ramps"]:
		if not ramp.has("gap"):
			continue
		jumps += 1
		# El salto con agua se compone de las rampas, la lámina y la fuente, con un mismo origen.
		var parts: Array[Mesh] = []
		for prefix: String in ["jump_%s", "ReflectionPlane_%s", "WaterBasin_%s"]:
			var part: Mesh = models.get(prefix % ramp["model"])
			if part != null:
				parts.append(part)
		JumpModels.check(self, ramp, models["jump_%s" % ramp["model"]], parts)
	assert_equal(jumps, expected, "%s: saltos" % id)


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

