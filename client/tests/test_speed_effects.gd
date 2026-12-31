extends "res://tests/base_test.gd"
## Sensación de velocidad: intensidad, amortiguación, ajuste, reinicios y sin nodos nuevos.

const SpeedFeel: GDScript = preload("res://presentation/speed_feel.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Synth: GDScript = preload("res://presentation/audio/sound_synth.gd")
const TrackFixture: GDScript = preload("res://tests/track_fixture.gd")

const PATH: String = "user://test_speed_options.json"
const STEP: float = 1.0 / 60.0

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	for file: String in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


func test_curve_for_every_vehicle() -> void:
	var config: RaceConfig = RaceSetup.create(2, VehicleState.Category.GROUND, true)
	for category: VehicleState.Category in [VehicleState.Category.GROUND,
			VehicleState.Category.AIR, VehicleState.Category.SPACE]:
		var tuning: VehicleTuning = config.tuning_for(category)
		for id: StringName in RaceSetup.ARCHETYPES:
			var top: float = tuning.max_speed_for(RaceSetup.archetype(id))
			assert_equal(SpeedFeel.speed_ratio(0.0, top), 0.0, "en reposo")
			assert_equal(SpeedFeel.speed_ratio(top * 0.34, top), 0.0, "despacio")
			assert_near(SpeedFeel.speed_ratio(top, top), 1.0, 0.001, "a la máxima")
			assert_true(SpeedFeel.speed_ratio(top * tuning.turbo_speed_factor, top) > 1.4,
					"con impulsor")
	var last: float = 0.0
	for step: int in 400:
		var value: float = SpeedFeel.speed_ratio(step * 0.5, 100.0)
		assert_true(value >= last and value - last < 0.02, "continua y creciente en %d" % step)
		last = value
	assert_equal(last, SpeedFeel.LIMIT, "tope")


func test_damping() -> void:
	var value: float = 0.0
	value = SpeedFeel.damp(value, 1.0, STEP)
	assert_true(value > 0.0 and value < 0.2, "sube de a poco: %f" % value)
	for step: int in 120:
		value = SpeedFeel.damp(value, 1.0, STEP)
	assert_near(value, 1.0, 0.01, "llega")
	value = SpeedFeel.damp(value, 0.0, STEP)
	assert_true(value > 0.9, "un choque no la corta en seco")
	for step: int in 240:
		value = SpeedFeel.damp(value, 0.0, STEP)
	assert_equal(value, 0.0, "termina en cero")


func test_setting_saved_and_old_file() -> void:
	var settings: GraphicsSettings = GraphicsSettings.new()
	settings.path = PATH
	assert_equal(settings.speed_effect_percent, 100)
	for percent: int in [0, 50, 100]:
		settings.speed_effect_percent = percent
		settings.save()
		var loaded: GraphicsSettings = GraphicsSettings.new()
		loaded.path = PATH
		loaded.load_saved()
		assert_equal(loaded.speed_effect_percent, percent)
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{\"version\": 1, \"level\": 0, \"flashes_percent\": 50}")
	file.close()
	settings.speed_effect_percent = 0
	settings.load_saved()
	assert_equal(settings.speed_effect_percent, 100, "archivo anterior al ajuste")
	assert_equal(settings.flashes_percent, 50)


func test_camera_field_of_view() -> void:
	var fixture: TrackFixture = TrackFixture.create_flat()
	var target := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.15, 0.0))
	for row: Array in [[0.0, 70.0, 70.0], [0.5, 78.0, 82.0], [1.0, 86.0, 92.4]]:
		var camera: ChaseCamera = _add(ChaseCamera.new()) as ChaseCamera
		camera.strength = row[0]
		camera.snap(target, VehicleState.Category.GROUND, fixture.world)
		camera.follow(target, false, fixture.world, STEP, 1.0)
		assert_near(camera.fov, row[1], 0.01, "máxima al %d" % (row[0] * 100))
		camera.follow(target, false, fixture.world, STEP, 1.5)
		assert_near(camera.fov, row[2], 0.01, "impulsor al %d" % (row[0] * 100))
		var cuts: int = camera.cuts
		camera.follow(target, true, fixture.world, STEP, 1.5)
		assert_equal(camera.cuts, cuts + 1, "mirar atrás es un corte")
		camera.snap(target, VehicleState.Category.GROUND, fixture.world)
		assert_near(camera.fov, 70.0, 0.001, "al colocar vuelve al reposo")
		assert_equal(camera.cuts, cuts + 2)
	fixture.dispose()


func _race(category: VehicleState.Category, track: String) -> RaceView:
	var options: RaceOptions = RaceOptions.new()
	options.choose_track(track)
	options.category = category
	var view: RaceView = RaceView.new()
	view.options = options
	view.audio = _add(AudioDirector.new()) as AudioDirector
	_add(view)
	view.set_physics_process(false)
	view.source.state.phase = RaceState.Phase.RUNNING
	await _frames(5)
	return view


func _drive(view: RaceView, factor: float) -> void:
	var config: RaceConfig = view.source.config
	for vehicle: VehicleState in view.source.state.vehicles:
		var top: float = config.tuning_for(vehicle.category).max_speed_for(
				config.participants[vehicle.id].stats)
		vehicle.linear_velocity = Basis(vehicle.rotation) * Vector3(0.0, 0.0, -top * factor)
		vehicle.angular_velocity = Vector3(0.0, 1.0, 0.0)
		vehicle.grounded = true
		vehicle.drift_ticks = 10
		vehicle.turbo_ticks = 60 if factor > 1.0 else 0


func test_resets_on_respawn_and_spectating() -> void:
	var view: RaceView = await _race(VehicleState.Category.GROUND, "kitchen_arena")
	_drive(view, 1.0)
	for step: int in 90:
		view._speed.measure(1.0, STEP)
	var id: int = view.source.player_id
	assert_true(view._speed.intensity(id) > 0.9, "a fondo")
	view.source.state.vehicles[id].respawn_ticks = 10
	view._speed.measure(1.0, STEP)
	assert_equal(view._speed.intensity(id), 0.0, "al reaparecer")
	assert_true(view._speed.intensity(0) > 0.9)
	view._speed.watch(0)
	assert_equal(view._speed.intensity(0), 0.0, "al cambiar de espectador")


func test_no_nodes_per_frame() -> void:
	for row: Array in [[VehicleState.Category.GROUND, "kitchen"],
			[VehicleState.Category.AIR, "park"], [VehicleState.Category.SPACE, "ship"]]:
		var view: RaceView = await _race(row[0], row[1])
		_drive(view, 1.5)
		for step: int in 90:
			view._speed.measure(1.0, STEP)
		await _frames(5)
		var before: int = _tree().get_node_count()
		for step: int in 30:
			view._speed.update(view.source.player_id, STEP)
			await _frames(1)
		assert_equal(_tree().get_node_count(), before, "categoría %d" % row[0])
		after_each()


func test_declared_geometry_is_on_the_model() -> void:
	for archetype: int in 4:
		var plane: Object = VehicleModels.create(VehicleState.Category.AIR, archetype, 0)
		var box: AABB = (plane.get("_meshes")[&"Body"] as Mesh).get_aabb()
		var tip: Vector3 = plane.get("wing_tip")
		assert_near(tip.x, box.end.x, 0.12, "punta del ala %d" % archetype)
		var ship: Object = VehicleModels.create(VehicleState.Category.SPACE, archetype, 0)
		var hull: AABB = (ship.get("_meshes")[&"Glow"] as Mesh).get_aabb().grow(0.05)
		var nozzles: Array[Vector4] = ship.get("nozzles")
		assert_true(not nozzles.is_empty())
		for nozzle: Vector4 in nozzles:
			assert_true(hull.has_point(Vector3(nozzle.x, nozzle.y, nozzle.z)),
					"tobera %s de la nave %d" % [nozzle, archetype])


func test_sound_loops() -> void:
	for category: int in 3:
		var wind: AudioStreamWAV = Synth.wind(category)
		assert_equal(wind.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		var first: int = wind.data.decode_s16(0)
		var last: int = wind.data.decode_s16(wind.data.size() - 2)
		assert_true(absi(first - last) < 12000, "empalme %d: %d" % [category, absi(first - last)])
