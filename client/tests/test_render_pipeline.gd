extends "res://tests/base_test.gd"
## Ajustes de dibujo: fixer, reflejo del agua, calidad por nivel y luces de los vehículos.

const Fixer: GDScript = preload("res://presentation/render_pipeline_fixer.gd")
const PlanarReflection: GDScript = preload("res://presentation/planar_reflection.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")

const WATCHED: Array[String] = ["tonemap_mode", "tonemap_exposure", "tonemap_white",
	"glow_intensity", "glow_hdr_threshold", "volumetric_fog_density", "volumetric_fog_enabled"]


func test_fixer_is_idempotent() -> void:
	var root: Node3D = _scene()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var fixer: Fixer = Fixer.new()
	root.add_child(fixer)
	fixer.apply(root)
	var nodes: int = _count(root)
	var values: Array = _values(root)
	fixer.apply(root)
	assert_equal(_count(root), nodes, "nodos")
	assert_equal(_values(root), values, "propiedades")
	assert_true(root.has_node(^"ReflectionPlane_x/PlanarReflection"), "sin reflejo")
	var basin := root.get_node(^"WaterBasin_x") as MeshInstance3D
	assert_true(basin.material_overlay is ShaderMaterial, "sin cáusticas")
	root.free()


func test_fixer_sets_aces_on_a_copy() -> void:
	var source: Node3D = _scene()
	for child: Node in source.get_children():
		child.owner = source
	var packed := PackedScene.new()
	assert_equal(packed.pack(source), OK, "empaquetado")
	source.free()
	var first: Node3D = packed.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(first)
	var fixer: Fixer = Fixer.new()
	first.add_child(fixer)
	fixer.apply(first)
	assert_equal(_environment(first).tonemap_mode, Environment.TONE_MAPPER_ACES, "ACES")
	var second: Node3D = packed.instantiate()
	assert_equal(_environment(second).tonemap_mode, Environment.TONE_MAPPER_LINEAR,
			"cambió la escena en caché")
	first.free()
	second.free()


## Un punto del agua se ve en la misma u y en 1 - v; lo reflejado, donde la principal ve su
## imagen.
func test_mirror_camera() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 600)
	(Engine.get_main_loop() as SceneTree).root.add_child(viewport)
	var main := Camera3D.new()
	var mirror := Camera3D.new()
	viewport.add_child(main)
	viewport.add_child(mirror)
	var plane := Vector3(3.0, 2.0, -4.0)
	main.look_at_from_position(Vector3(10.0, 9.0, 12.0), Vector3(1.0, 2.0, -3.0))
	main.rotate_object_local(Vector3.BACK, 0.2)
	mirror.global_transform = PlanarReflection.mirror_transform(main.global_transform, plane,
			Vector3.UP)
	assert_true(absf(mirror.global_transform.basis.determinant() - 1.0) < 0.001, "determinante")
	assert_true(absf(mirror.global_position.y - (2.0 * plane.y - 9.0)) < 0.001, "altura")
	for point: Vector3 in [Vector3(0, 2, 0), Vector3(2, 2, -6), Vector3(1, 5, -4)]:
		var reflected := Vector3(point.x, 2.0 * plane.y - point.y, point.z)
		var seen: Vector2 = main.unproject_position(reflected)
		var drawn: Vector2 = mirror.unproject_position(point)
		assert_true(drawn.distance_to(Vector2(seen.x, 600.0 - seen.y)) < 0.01,
				"%s: %s frente a %s" % [point, drawn, seen])
	viewport.free()


func test_quality_tables() -> void:
	var expected: Array[Array] = [
		[GraphicsQuality.Level.LOW, false, 0.0, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
				RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED],
		[GraphicsQuality.Level.MEDIUM, false, 0.5, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
				RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM],
		[GraphicsQuality.Level.HIGH, true, 1.0, RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
				RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH],
	]
	for row: Array in expected:
		var level: GraphicsQuality.Level = row[0]
		assert_equal([level, GraphicsQuality.VOLUMETRIC_FOG[level],
				GraphicsQuality.PLANAR_SCALE[level], GraphicsQuality.SHADOW_FILTER[level],
				GraphicsQuality.SUBSURFACE[level]], row, "nivel %d" % level)


func test_lamp_surface_has_its_own_material() -> void:
	var model: ToyModel = VehicleModels.create(VehicleState.Category.GROUND, 0,
			ToyPalette.Paint.RED)
	var mesh := ArrayMesh.new()
	for label: String in ["Paint", ToyModel.LAMP_SURFACE]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		var source := StandardMaterial3D.new()
		source.resource_name = label
		mesh.surface_set_material(mesh.get_surface_count() - 1, source)
	model._meshes[&"Body"] = mesh
	var body: MeshInstance3D = model.body()
	var paint := body.get_surface_override_material(0) as ShaderMaterial
	var lamp := body.get_surface_override_material(1) as ShaderMaterial
	assert_true(body.material_override == null, "material único")
	assert_true(paint != null and lamp != null and paint.shader != lamp.shader, "dos materiales")
	model.set_damage(0.5)
	assert_equal(lamp.get_shader_parameter(&"damage"), 0.5, "daño en las luces")
	body.free()


func _scene() -> Node3D:
	var root := Node3D.new()
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.name = "World"
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	sun.rotation_degrees = Vector3(-48.0, 62.0, 0.0)
	root.add_child(sun)
	var water := MeshInstance3D.new()
	water.name = "ReflectionPlane_x"
	water.mesh = PlaneMesh.new()
	root.add_child(water)
	var basin := MeshInstance3D.new()
	basin.name = "WaterBasin_x"
	var box := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.ao_enabled = true
	box.material = material
	basin.mesh = box
	root.add_child(basin)
	return root


func _environment(root: Node3D) -> Environment:
	return (root.get_node(^"World") as WorldEnvironment).environment


func _count(node: Node) -> int:
	return node.find_children("*", "", true, false).size()


func _values(root: Node3D) -> Array:
	var result: Array = [_environment(root)]
	for property: String in WATCHED:
		result.append(_environment(root).get(property))
	var basin := root.get_node(^"WaterBasin_x") as MeshInstance3D
	result.append_array([basin.material_overlay,
			(basin.mesh.surface_get_material(0) as StandardMaterial3D).ao_light_affect,
			(root.get_node(^"ReflectionPlane_x") as MeshInstance3D).material_override])
	return result
