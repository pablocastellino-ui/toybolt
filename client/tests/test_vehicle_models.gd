extends "res://tests/base_test.gd"
## Modelos por categoría y arquetipo: presupuesto, envolvente común y piezas.

const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")
const CarModel: GDScript = preload("res://presentation/car_model.gd")
const AircraftModel: GDScript = preload("res://presentation/aircraft_model.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const BoosterPack: GDScript = preload("res://presentation/booster_pack.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const ShipModel: GDScript = preload("res://presentation/ship_model.gd")

const MAX_TRIANGLES: int = 15000
const GROUND: VehicleState.Category = VehicleState.Category.GROUND
const AIR: VehicleState.Category = VehicleState.Category.AIR
const SPACE: VehicleState.Category = VehicleState.Category.SPACE


func test_each_archetype_has_its_own_model() -> void:
	assert_equal(VehicleModels.ARCHETYPE_NAMES.size(), RaceSetup.ARCHETYPES.size())
	for category: VehicleState.Category in [GROUND, AIR, SPACE]:
		var names: Array[String] = VehicleModels.labels(category)
		assert_equal(names.size(), RaceSetup.ARCHETYPES.size(), "nombres")
		var meshes: Array[Mesh] = []
		for archetype: int in RaceSetup.ARCHETYPES.size():
			var model: ToyModel = _model(category, archetype)
			var body: MeshInstance3D = model.body()
			assert_true(not body.mesh in meshes, "%s repite modelo" % names[archetype])
			meshes.append(body.mesh)
			body.free()


func test_triangle_budget() -> void:
	for category: VehicleState.Category in [GROUND, AIR, SPACE]:
		for archetype: int in RaceSetup.ARCHETYPES.size():
			var view: VehicleView = _view(category, archetype)
			var triangles: int = 0
			for node: Node in view.find_children("*", "MeshInstance3D", true, false):
				var instance := node as MeshInstance3D
				if instance.get_parent() is BoosterPack:
					continue
				for surface: int in instance.mesh.get_surface_count():
					triangles += instance.mesh.surface_get_arrays(surface)[
							Mesh.ARRAY_INDEX].size() / 3
			assert_true(triangles > 1000 and triangles <= MAX_TRIANGLES, "%s: %d triángulos"
					% [VehicleModels.vehicle_name(category, archetype), triangles])
			view.free()


## El volumen de choque es el mismo para toda la categoría: el modelo no puede salirse.
func test_cars_share_the_envelope() -> void:
	for archetype: int in RaceSetup.ARCHETYPES.size():
		var name: String = VehicleModels.vehicle_name(GROUND, archetype)
		var model := _model(GROUND, archetype) as CarModel
		var box: AABB = _bounds(model)
		assert_true(box.size.z >= 3.1 and box.size.z <= 3.75, "%s: largo %.2f" % [name, box.size.z])
		assert_true(box.size.x >= 1.5 and box.size.x <= 2.05, "%s: ancho %.2f" % [name, box.size.x])
		assert_true(box.position.y > -1.15, "%s: toca el suelo" % name)
		assert_true(box.end.y <= 0.55, "%s: alto %.2f" % [name, box.end.y])
		assert_true(absf(model.wheel_offset.y - 1.0) <= 0.15, "%s: entre ejes" % name)
		var wheel: MeshInstance3D = model.wheel(false)
		assert_true(absf(wheel.mesh.get_aabb().size.y * 0.5 - model.wheel_radius) < 0.03,
				"%s: radio de rueda" % name)
		wheel.free()


## Las alas chocan (RF-89): la cápsula de air.tres debe coincidir con las de cada avión.
func test_aircraft_wings_match_the_collision() -> void:
	var tuning := load("res://content/vehicles/tuning/air.tres") as VehicleTuning
	for archetype: int in RaceSetup.ARCHETYPES.size():
		var name: String = VehicleModels.vehicle_name(AIR, archetype)
		var model := _model(AIR, archetype) as AircraftModel
		var body: MeshInstance3D = model.body()
		var half_span: float = 0.0
		for point: Vector3 in body.mesh.get_faces():
			half_span = maxf(half_span, absf(point.x))
		assert_true(absf(half_span - tuning.wing_half_span) <= 0.15,
				"%s: medio ala %.2f" % [name, half_span])
		# Desde arriba, sobre el eje de la cápsula: la primera chapa es el ala.
		var surface: TriangleMesh = body.mesh.generate_triangle_mesh()
		body.free()
		for x: float in [-1.8, -1.3, 1.3, 1.8]:
			var hit: Dictionary = surface.intersect_ray(Vector3(x, 3.0, tuning.wing_offset.z),
					Vector3.DOWN)
			assert_true(not hit.is_empty() and absf((hit["position"] as Vector3).y
					- tuning.wing_offset.y) <= tuning.wing_radius,
					"%s: ala en %.1f a %s" % [name, x, hit.get("position")])
		assert_true(model.hubs.size() >= 1, "%s: sin hélice" % name)


## Las naves comparten la cápsula de choque (radio 1,05, medio largo 0,75).
func test_ships_share_the_envelope() -> void:
	for archetype: int in RaceSetup.ARCHETYPES.size():
		var name: String = VehicleModels.vehicle_name(SPACE, archetype)
		var model := _model(SPACE, archetype) as ShipModel
		var body: MeshInstance3D = model.body()
		var glow: MeshInstance3D = model.glow()
		var box: AABB = body.mesh.get_aabb().merge(glow.mesh.get_aabb())
		assert_true(box.size.x >= 2.0 and box.size.x <= 2.5, "%s: ancho %.2f" % [name, box.size.x])
		assert_true(box.size.z >= 2.3 and box.size.z <= 3.8, "%s: largo %.2f" % [name, box.size.z])
		assert_true(box.size.y <= 1.5, "%s: alto %.2f" % [name, box.size.y])
		assert_true(box.position.y >= -0.6 and box.end.y <= 1.1, "%s: descentrada" % name)
		# Carrocería opaca y luces; aparte, el vidrio y el brillo.
		assert_equal(body.mesh.get_surface_count(), 2, "%s: superficies" % name)
		assert_true(model.socket.y < 0.0, "%s: encastre" % name)
		body.free()
		glow.free()


func test_ships_carry_the_participant_colour() -> void:
	for archetype: int in RaceSetup.ARCHETYPES.size():
		var model: ToyModel = VehicleModels.create(SPACE, archetype, ToyPalette.Paint.GREEN)
		var body: MeshInstance3D = model.body()
		var material := body.get_surface_override_material(0) as ShaderMaterial
		assert_equal(material.get_shader_parameter(&"paint_color"),
				ToyPalette.COLORS[ToyPalette.Paint.GREEN])
		body.free()


func test_dash_tilts_toward_its_side_and_ends() -> void:
	var view: VehicleView = _view(SPACE, 0)
	var hull := view.get_child(0) as Node3D
	var cooldown: int = (load("res://content/vehicles/tuning/space.tres") as VehicleTuning) \
			.dash_cooldown_ticks
	view.set_dash(cooldown - 10, cooldown)
	view.animate(0.0, 0.0, false, 0.0)
	assert_true(hull.rotation.z < -0.3, "derecha: %.2f" % hull.rotation.z)
	view.set_dash(-(cooldown - 10), cooldown)
	view.animate(0.0, 0.0, false, 0.0)
	assert_true(hull.rotation.z > 0.3, "izquierda: %.2f" % hull.rotation.z)
	view.set_dash(cooldown / 2, cooldown)
	view.animate(0.0, 0.0, false, 0.0)
	assert_true(absf(hull.rotation.z) < 0.05, "terminada: %.2f" % hull.rotation.z)
	view.free()


## La carrocería se inclina hacia afuera y las ruedas quedan apoyadas.
func test_cars_lean_in_corners() -> void:
	for archetype: int in RaceSetup.ARCHETYPES.size():
		var name: String = VehicleModels.vehicle_name(GROUND, archetype)
		var view: VehicleView = _view(GROUND, archetype)
		var body := view.get_child(0) as Node3D
		var wheel := view._wheels[0].get_parent_node_3d()
		var rest: Vector3 = wheel.position
		var peak: float = 0.0
		for step: int in 120:
			view.animate(82.5, 1.5, false, 1.0 / 60.0)
			view.settle(0.0, true, 1.0 / 60.0)
			peak = minf(peak, body.rotation.z)
		var lean: float = rad_to_deg(body.rotation.z)
		assert_true(lean < -5.0 and lean > -14.0, "%s: rolido %.1f" % [name, lean])
		assert_true(rad_to_deg(peak) < lean - 0.5, "%s: sin rebote" % name)
		assert_true(view._glass.transform.basis.is_equal_approx(body.transform.basis),
				"%s: el vidrio no acompaña" % name)
		assert_equal(wheel.position, rest, "%s: la rueda se movió" % name)
		view.animate(0.0, 0.0, false, 1.0 / 60.0)
		view.animate(0.0, 0.0, false, 1.0 / 60.0)
		view.animate(0.0, 0.0, false, 1.0 / 60.0)
		assert_true(body.rotation.x < 0.0, "%s: no clava la trompa al frenar" % name)
		for step: int in 180:
			view.animate(0.0, 0.0, false, 1.0 / 60.0)
		assert_true(absf(body.rotation.z) < 0.01 and absf(body.rotation.x) < 0.01,
				"%s: no vuelve" % name)
		view.free()


## Los golpes y el humo salen de la chapa, no del aire.
func test_damage_points_are_on_the_model() -> void:
	for category: VehicleState.Category in [GROUND, AIR, SPACE]:
		for archetype: int in RaceSetup.ARCHETYPES.size():
			var name: String = VehicleModels.vehicle_name(category, archetype)
			var model: ToyModel = _model(category, archetype)
			var glass: MeshInstance3D = model.glass()
			var body: MeshInstance3D = model.body()
			var body_surface: TriangleMesh = body.mesh.generate_triangle_mesh()
			var glass_surface: TriangleMesh = glass.mesh.generate_triangle_mesh()
			assert_true(model.rear_dents.size() >= 2 and model.dents.size() >= 6
					and model.glass_hits.size() >= 2, "%s: faltan golpes" % name)
			for hit: Array in model.rear_dents + model.dents:
				_check_hit(body_surface, hit, "%s: golpe" % name)
			for hit: Array in model.glass_hits:
				_check_hit(glass_surface, hit, "%s: vidrio" % name)
			assert_true(_bounds(model).grow(0.1).has_point(model.engine), "%s: humo" % name)
			body.free()
			glass.free()


func _check_hit(surface: TriangleMesh, hit: Array, message: String) -> void:
	var inward: Vector3 = (hit[1] as Vector3).normalized()
	var near: Vector3 = hit[0]
	var found: Dictionary = surface.intersect_ray(near - inward * 3.0, inward)
	assert_true(not found.is_empty() and (found["position"] as Vector3).distance_to(near) < 0.45,
			"%s en %s cae en %s" % [message, near, found.get("position")])


func _model(category: VehicleState.Category, archetype: int) -> ToyModel:
	return VehicleModels.create(category, archetype, ToyPalette.Paint.RED)


func _bounds(model: ToyModel) -> AABB:
	var body: MeshInstance3D = model.body()
	var box: AABB = body.mesh.get_aabb()
	body.free()
	return box


func _view(category: VehicleState.Category, archetype: int) -> VehicleView:
	var view: VehicleView = VehicleView.new()
	view.category = category
	view.archetype = archetype
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view


func test_nose_and_tail_follow_the_motion() -> void:
	for category: int in VehicleState.Category.size():
		var view: VehicleView = _view(category as VehicleState.Category, 0)
		var up: Vector3 = _attitude(view, Vector3(0, 30, -75), 0.0)
		if category == VehicleState.Category.GROUND:
			assert_near(up.x, 0.0, 0.001, "el auto no levanta el morro")
		else:
			assert_true(up.x > 0.4 and up.x < 0.75, "sube el morro: %f" % up.x)
			view.reset_attitude()
			assert_true(_attitude(view, Vector3(0, -30, -75), 0.0).x < -0.4, "baja el morro")
		view.reset_attitude()
		var left: float = _attitude(view, Vector3(0, 0, -75), 2.5).y
		assert_true(left > 0.1, "se cruza hacia adentro: %f" % left)
		# Al enderezar la cola pasa de largo y se asienta.
		var lowest: float = 0.0
		for frame: int in 120:
			lowest = minf(lowest, view.attitude(Quaternion.IDENTITY, Vector3(0, 0, -75), 0.0,
					true, 1.0 / 60.0).basis.get_euler().y)
		assert_true(lowest < -0.01, "colea: %f" % lowest)
		assert_near(_attitude(view, Vector3(0, 0, -75), 0.0).y, 0.0, 0.01, "se asienta")
		view.free()


func _attitude(view: VehicleView, velocity: Vector3, yaw_rate: float) -> Vector3:
	var result := Transform3D.IDENTITY
	for frame: int in 90:
		result = view.attitude(Quaternion.IDENTITY, velocity, yaw_rate, true, 1.0 / 60.0)
	return result.basis.get_euler()
