extends "res://tests/base_test.gd"
## Autos con física de cuerpo rígido y suspensión por rayos (scenes/vehicles/).

const SCENES: Array[PackedScene] = [
	preload("res://scenes/vehicles/hatch.tscn"),
	preload("res://scenes/vehicles/buggy.tscn"),
	preload("res://scenes/vehicles/roadster.tscn"),
	preload("res://scenes/vehicles/pickup.tscn"),
]
## Separación entre autos: se prueban todos a la vez.
const LANE: float = 60.0

var _world: Node3D
var _cars: Array[HeavyScaleVehicle] = []


func before_each() -> void:
	_world = Node3D.new()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	_world.add_child(ground)
	for index: int in SCENES.size():
		var car := SCENES[index].instantiate() as HeavyScaleVehicle
		car.position.x = index * LANE
		_world.add_child(car)
		_cars.append(car)
	# Lejos de lo que hayan dejado otras pruebas.
	_world.position = Vector3(0.0, 500.0, 0.0)
	(Engine.get_main_loop() as SceneTree).root.add_child(_world)


func after_each() -> void:
	for action: String in ["accelerate", "steer_left"]:
		Input.action_release(action)
	_world.free()


func test_scale_wheels_and_mass() -> void:
	for car: HeavyScaleVehicle in _cars:
		var body := car.get_node("Model/Body") as MeshInstance3D
		var box: AABB = body.mesh.get_aabb()
		assert_true(absf(box.size.z - 1.0) < 0.01, "%s: largo %.3f" % [car.name, box.size.z])
		assert_true(car.mass >= 1200.0 and car.mass <= 2400.0, "%s: masa" % car.name)
		assert_true(car.continuous_cd, "%s: sin CCD" % car.name)
		assert_equal(car.wheels.size(), 4, "%s: ruedas" % car.name)
		for wheel: Node3D in car.wheels:
			var tire: AABB = (wheel as MeshInstance3D).mesh.get_aabb()
			var center: Vector3 = tire.get_center()
			assert_true(Vector2(center.y, center.z).length() < 0.001,
					"%s: pivote de %s" % [car.name, wheel.name])
			assert_true(absf(tire.size.y * 0.5 - car.wheel_radius) < 0.001,
					"%s: radio de %s" % [car.name, wheel.name])


func test_rests_on_its_wheels() -> void:
	await _steps(60)
	for car: HeavyScaleVehicle in _cars:
		assert_true(absf(car.position.y) < 0.005, "%s: altura %.3f" % [car.name, car.position.y])
		assert_true(car.linear_velocity.length() < 0.05, "%s: no se queda quieto" % car.name)
		assert_true(car.global_basis.y.y > 0.999, "%s: inclinado en reposo" % car.name)


func test_corner_leans_outward_without_tipping() -> void:
	Input.action_press("accelerate")
	await _steps(75)
	Input.action_press("steer_left")
	await _steps(45)
	for car: HeavyScaleVehicle in _cars:
		var lean: float = rad_to_deg(asin(car.global_basis.x.y))
		assert_true(car.angular_velocity.y > 0.5,
				"%s: no dobla: %.2f" % [car.name, car.angular_velocity.y])
		assert_true(lean < -2.0 and lean > -12.0, "%s: rolido %.1f" % [car.name, lean])
		var slip: float = absf(car.linear_velocity.signed_angle_to(-car.global_basis.z,
				Vector3.UP))
		assert_true(rad_to_deg(slip) < 20.0, "%s: trompo: %.1f" % [car.name, rad_to_deg(slip)])


func _steps(count: int) -> void:
	for step: int in count:
		await (Engine.get_main_loop() as SceneTree).physics_frame
