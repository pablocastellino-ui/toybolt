extends "res://tests/base_test.gd"
## Escena horneada de la Cocina (tools/bake_track.ps1): solo visual, y no toca las colisiones.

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
	assert_equal(track.find_children("*", "GeometryInstance3D", false, false).size(), 0,
			"quedaron mallas armadas por código")
	track.free()
