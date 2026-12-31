extends "res://tests/base_test.gd"
## Cámara macro: campo de visión, foco sobre el vehículo, calidad y muros.

const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const TrackFixture: GDScript = preload("res://tests/track_fixture.gd")

const CENTRE: Vector3 = Vector3(0.0, 1.15, 0.0)

var _fixture: TrackFixture
var _quality: GraphicsQuality.Level


func before_each() -> void:
	_quality = GraphicsQuality.current
	_fixture = TrackFixture.create_flat()


func after_each() -> void:
	_set_quality(_quality)
	_fixture.dispose()


func test_fov_stays_in_macro_range() -> void:
	var camera: DieCastMacroCamera = _camera(DieCastMacroCamera.new())
	var target := Transform3D(Basis.IDENTITY, CENTRE)
	camera.snap(target, VehicleState.Category.GROUND, _fixture.world)
	assert_near(camera.fov, 38.0, 0.001, "parado")
	for step: int in 240:
		camera.follow(target, false, _fixture.world, 1.0 / 60.0, 1.0)
		assert_true(camera.fov >= 37.999 and camera.fov <= 51.001, "fov %.3f" % camera.fov)
	assert_near(camera.fov, 51.0, 0.01, "a la velocidad máxima")
	camera.free()


func test_vehicle_stays_sharp() -> void:
	_set_quality(GraphicsQuality.Level.HIGH)
	var camera: DieCastMacroCamera = _camera(DieCastMacroCamera.new())
	var target := Transform3D(Basis.IDENTITY, CENTRE)
	camera.snap(target, VehicleState.Category.GROUND, _fixture.world)
	_assert_sharp(camera, target.origin, "al colocar")
	for step: int in 60:
		target.origin += Vector3(0.0, 0.0, -1.5)
		camera.follow(target, step > 30, _fixture.world, 1.0 / 60.0, 1.5)
		_assert_sharp(camera, target.origin, "cuadro %d" % step)
	camera.free()


func test_quality_toggles_blur() -> void:
	var camera: DieCastMacroCamera = _camera(DieCastMacroCamera.new())
	var target := Transform3D(Basis.IDENTITY, CENTRE)
	var lens := camera.attributes as CameraAttributesPractical
	_set_quality(GraphicsQuality.Level.LOW)
	camera.snap(target, VehicleState.Category.GROUND, _fixture.world)
	assert_true(not lens.dof_blur_near_enabled and not lens.dof_blur_far_enabled, "Baja")
	_set_quality(GraphicsQuality.Level.HIGH)
	camera.follow(target, false, _fixture.world, 1.0 / 60.0)
	assert_true(lens.dof_blur_near_enabled and lens.dof_blur_far_enabled, "Alta")
	camera.free()


func test_does_not_cross_wall() -> void:
	# Cara delantera del muro en z = 5, detrás de un vehículo que mira a -Z.
	_fixture.add_box(Vector3(0.0, 20.0, 6.0), Vector3(40.0, 40.0, 2.0))
	await (Engine.get_main_loop() as SceneTree).physics_frame
	var camera: DieCastMacroCamera = _camera(DieCastMacroCamera.new())
	camera.snap(Transform3D(Basis.IDENTITY, CENTRE), VehicleState.Category.GROUND, _fixture.world)
	assert_true(camera.global_position.z < 5.0, "cruzó el muro: %s" % camera.global_position)
	camera.free()


func test_chase_camera_is_unchanged() -> void:
	var camera: ChaseCamera = _camera(ChaseCamera.new())
	camera.snap(Transform3D(Basis.IDENTITY, CENTRE), VehicleState.Category.GROUND, _fixture.world)
	assert_near(camera.fov, 70.0, 0.001, "fov")
	assert_true(camera.attributes == null, "sin atributos")
	assert_true(camera.global_position.distance_to(CENTRE + Vector3(0.0, 4.6, 8.0)) < 0.01,
			"posición %s" % camera.global_position)
	camera.free()


# Una variable estática no se asigna a través de la constante: se hace con una instancia.
func _set_quality(level: GraphicsQuality.Level) -> void:
	var quality: GraphicsQuality = GraphicsQuality.new()
	quality.current = level


func _camera(camera: Camera3D) -> Camera3D:
	(Engine.get_main_loop() as SceneTree).root.add_child(camera)
	return camera


func _assert_sharp(camera: DieCastMacroCamera, vehicle: Vector3, label: String) -> void:
	var lens := camera.attributes as CameraAttributesPractical
	var distance: float = camera.global_position.distance_to(vehicle)
	assert_true(lens.dof_blur_near_distance < distance and distance < lens.dof_blur_far_distance,
			"%s: %.2f fuera de %.2f-%.2f"
			% [label, distance, lens.dof_blur_near_distance, lens.dof_blur_far_distance])
