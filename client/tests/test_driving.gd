extends "res://tests/base_test.gd"
## Manejo terrestre y aéreo. Márgenes amplios: no dependen de valores exactos.

const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const TestTrack: GDScript = preload("res://content/tracks/test_track.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const CARPET: SurfaceProperties = preload("res://content/tracks/surfaces/carpet.tres")

const GROUND: VehicleState.Category = VehicleState.Category.GROUND
const AIR: VehicleState.Category = VehicleState.Category.AIR

var _fixture: Fixture
var _simulation: RaceSimulation
var _car: VehicleState


func after_each() -> void:
	if _fixture != null:
		_fixture.dispose()


func _start(category: VehicleState.Category, fixture: Fixture = null) -> void:
	if _fixture != null and fixture != _fixture:
		_fixture.dispose()
	_fixture = fixture if fixture != null else Fixture.create_flat()
	var config: RaceConfig = RaceSetup.create(1, category)
	config.max_ticks = 1000000
	config.countdown_ticks = 0
	_simulation = RaceSimulation.new(config, _fixture.world, _fixture.track)
	_simulation.start()
	_car = _simulation.state.vehicles[0]


func _input(throttle: float = 0.0, steer: float = 0.0, brake: float = 0.0,
		drift: bool = false, pitch: float = 0.0) -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = throttle
	input.steer = steer
	input.brake = brake
	input.drift = drift
	input.pitch = pitch
	return input


func _run(input: VehicleInput, ticks: int) -> void:
	for index: int in ticks:
		_simulation.step({0: input})


func _speed() -> float:
	return Vector2(_car.linear_velocity.x, _car.linear_velocity.z).length()


func _max_speed() -> float:
	var config: RaceConfig = _simulation.config
	return config.tuning_for(_car.category).max_speed_for(config.participants[0].stats)


func _heading() -> float:
	return Basis(_car.rotation).get_euler().y


# Se coloca en el origen, lejos de los muros que se agreguen.
func _place(position: Vector3, forward: Vector3, speed: float) -> void:
	_car.position = position
	_car.rotation = VehicleMotion.rotation_from(forward.normalized(), Vector3.UP)
	_car.linear_velocity = forward.normalized() * speed


func test_car_rests_stable() -> void:
	_start(GROUND)
	_run(_input(), 120)
	var settled: Vector3 = _car.position
	_run(_input(), 240)
	assert_true(_car.grounded, "apoyado")
	assert_true(absf(_car.position.y - 1.15) < 0.15, "altura %f" % _car.position.y)
	assert_true(_car.position.distance_to(settled) < 0.01, "se mueve en reposo")
	assert_true(_car.linear_velocity.length() < 0.05, "velocidad en reposo")
	assert_true(Basis(_car.rotation).y.y > 0.999, "nivelado")


func test_car_reaches_but_does_not_exceed_max_speed() -> void:
	_start(GROUND)
	var fastest: float = 0.0
	for index: int in 420:
		_simulation.step({0: _input(1.0)})
		fastest = maxf(fastest, _speed())
	assert_true(_speed() > _max_speed() * 0.9, "solo llega a %f" % _speed())
	assert_true(fastest <= _max_speed() + 0.1, "supera la máxima: %f" % fastest)


func test_car_does_not_turn_when_stopped() -> void:
	_start(GROUND)
	_run(_input(), 60)
	var heading: float = _heading()
	_run(_input(0.0, 1.0), 120)
	assert_true(absf(angle_difference(heading, _heading())) < 0.01, "gira detenido")
	_run(_input(1.0, 1.0), 60)
	assert_true(angle_difference(heading, _heading()) < -0.2, "no gira a la derecha al andar")


func test_car_brakes_and_reverses() -> void:
	_start(GROUND)
	_run(_input(1.0), 240)
	var before: float = _speed()
	_run(_input(0.0, 0.0, 1.0), 20)
	assert_true(_speed() < before - 8.0, "frena poco: %f a %f" % [before, _speed()])
	_run(_input(0.0, 0.0, 1.0), 180)
	assert_true(_car.linear_velocity.dot(-Basis(_car.rotation).z) < -3.0, "no retrocede")


func test_drift_charges_and_gives_turbo() -> void:
	_start(GROUND)
	_run(_input(1.0), 240)
	_run(_input(1.0, 1.0, 0.0, true), 90)
	assert_true(_car.drift_ticks > 60, "carga %d" % _car.drift_ticks)
	assert_equal(_car.turbo_ticks, 0, "turbo antes de soltar")
	_run(_input(1.0), 1)
	assert_true(_car.turbo_ticks > 30, "turbo %d" % _car.turbo_ticks)
	assert_equal(_car.drift_ticks, 0, "carga consumida")
	_run(_input(1.0), 40)
	assert_true(_speed() > _max_speed() + 1.0, "el turbo no acelera: %f" % _speed())
	_run(_input(1.0), 300)
	assert_true(_speed() <= _max_speed() + 0.1, "no vuelve a la máxima")


func test_short_drift_gives_no_turbo() -> void:
	_start(GROUND)
	_run(_input(1.0), 240)
	_run(_input(1.0, 1.0, 0.0, true), 15)
	assert_true(_car.drift_ticks > 0, "no carga")
	_run(_input(1.0), 1)
	assert_equal(_car.turbo_ticks, 0, "turbo")
	assert_equal(_car.drift_ticks, 0, "carga")


func test_carpet_reduces_speed() -> void:
	_start(GROUND, Fixture.create_flat(CARPET))
	_run(_input(1.0), 420)
	assert_true(_speed() < _max_speed() * 0.75, "en alfombra va a %f" % _speed())
	assert_true(_speed() > _max_speed() * 0.45, "en alfombra casi no avanza")


func test_car_does_not_cross_walls_with_turbo() -> void:
	# Muro fino con la cara cercana en z = -20, de frente y en ángulo.
	for direction: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, -1), Vector3(3, 0, -1),
			Vector3(1, 0, -4)]:
		_start(GROUND)
		_fixture.add_box(Vector3(0, 3, -20.25), Vector3(2000, 6, 0.5))
		_place(Vector3(0, 1.15, 0), direction, 135.0)
		_car.turbo_ticks = 120
		var deepest: float = 0.0
		for index: int in 180:
			_simulation.step({0: _input(1.0)})
			deepest = minf(deepest, _car.position.z)
		assert_true(deepest > -19.5, "atraviesa en %s: z = %f" % [direction, deepest])
		assert_true(deepest < -17.0, "no llega al muro en %s" % direction)


func test_car_keeps_tangential_speed_on_wall() -> void:
	_start(GROUND)
	_fixture.add_box(Vector3(0, 3, -20.25), Vector3(600, 6, 0.5))
	_place(Vector3(0, 1.15, -16), Vector3(4, 0, -1), 30.0)
	_run(_input(1.0), 60)
	assert_true(_speed() > 20.0, "queda pegado al muro: %f" % _speed())


func test_plane_keeps_speed_and_corridor_with_extreme_inputs() -> void:
	_start(AIR, Fixture.create_test_track())
	var track: TrackDefinition = _fixture.track
	var config: RaceConfig = _simulation.config
	var minimum: float = config.air_tuning.min_speed_for(config.participants[0].stats)
	var random := RandomNumberGenerator.new()
	random.seed = 1234
	var input: VehicleInput = _input()
	var slowest: float = INF
	var worst_side: float = 0.0
	var lowest: float = INF
	var highest: float = -INF
	var respawns: int = 0
	for index: int in 3600:
		if index % 90 == 0:
			input = _input(float(random.randi_range(0, 1)), float(random.randi_range(-1, 1)),
					float(random.randi_range(0, 1)), false, float(random.randi_range(-1, 1)))
		_simulation.step({0: input})
		var offset: float = track.closest_offset(_car.position)
		var relative: Vector3 = _car.position - track.point_at(offset)
		var side: Vector3 = track.direction_at(offset).cross(Vector3.UP).normalized()
		worst_side = maxf(worst_side, absf(relative.dot(side)))
		lowest = minf(lowest, relative.y)
		highest = maxf(highest, relative.y)
		slowest = minf(slowest, _car.linear_velocity.length())
		respawns += int(_car.respawn_ticks > 0)
	assert_true(slowest > minimum - 0.01, "rapidez %f, mínima %f" % [slowest, minimum])
	assert_true(worst_side < track.corridor_half_width + 0.5, "lateral %f" % worst_side)
	assert_true(lowest > track.corridor_min_height - 0.7, "altura mínima %f" % lowest)
	var top: float = minf(track.corridor_max_height, config.air_tuning.max_height)
	assert_true(highest < top + 0.7, "altura máxima %f" % highest)
	assert_equal(respawns, 0, "reapariciones")


func test_plane_levels_when_released() -> void:
	_start(AIR)
	_run(_input(), 30)
	_run(_input(0.0, 1.0, 0.0, false, 1.0), 10)
	var angles: Vector3 = Basis(_car.rotation).get_euler()
	assert_true(angles.x > 0.1, "no sube: %f" % angles.x)
	assert_true(angles.z < -0.3, "no alabea: %f" % angles.z)
	_run(_input(), 90)
	angles = Basis(_car.rotation).get_euler()
	assert_true(absf(angles.x) < 0.02, "cabeceo %f" % angles.x)
	assert_true(absf(angles.z) < 0.02, "alabeo %f" % angles.z)


func test_respawn_after_120_ticks() -> void:
	for category: VehicleState.Category in [GROUND, AIR]:
		_start(category)
		_run(_input(1.0, 1.0), 90)
		var request: VehicleInput = _input()
		request.respawn = true
		_run(request, 1)
		var frozen: Vector3 = _car.position
		_run(_input(1.0), 119)
		assert_equal(_car.position, frozen, "se mueve mientras espera")
		assert_true(_car.respawn_ticks > 0, "reaparece antes")
		_run(_input(), 1)
		assert_equal(_car.respawn_ticks, 0, "no reapareció")
		# Vuelve al último punto de control cruzado (la meta), en su carril.
		var track: TrackDefinition = _fixture.track
		var offset: float = 0.0
		var expected_point: Vector3 = track.point_at(offset) \
				+ track.side_at(offset) * (-1.5 * (Respawn.LANE_SPACING if category == GROUND
						else Respawn.AIR_LANE_SPACING))
		var away: Vector3 = _car.position - expected_point
		away.y = 0.0
		assert_true(away.length() < 0.1, "lejos del punto de reaparición: %f" % away.length())
		var forward: Vector3 = -Basis(_car.rotation).z
		assert_true(forward.dot(_fixture.track.direction_at(offset)) > 0.99, "orientación")
		var config: RaceConfig = _simulation.config
		var expected: float = 0.0 if category == GROUND \
				else config.air_tuning.min_speed_for(config.participants[0].stats)
		assert_true(absf(_car.linear_velocity.length() - expected) < 0.01, "velocidad")


func test_respawn_when_falling() -> void:
	_start(GROUND)
	_car.position = Vector3(3, -20, -50)
	_run(_input(), 121)
	assert_equal(_car.respawn_ticks, 0, "no reapareció")
	assert_true(absf(_car.position.y - 1.15) < 0.1, "altura %f" % _car.position.y)


func _random_input(random: RandomNumberGenerator) -> VehicleInput:
	var input: VehicleInput = _input(random.randf(), random.randf_range(-1.0, 1.0),
			maxf(0.0, random.randf_range(-3.0, 1.0)), random.randf() < 0.5,
			random.randf_range(-1.0, 1.0))
	input.respawn = random.randf() < 0.002
	return input


func test_cars_slide_a_little_in_curves() -> void:
	_start(GROUND)
	_run(_input(1.0), 180)
	assert_true(_slip() < 0.5, "recto no derrapa: %f" % _slip())
	_run(_input(1.0, 1.0), 45)
	var plain: float = _slip()
	assert_true(plain > 12.0 and plain < 25.0, "la cola se abre un poco: %f" % plain)
	_run(_input(1.0), 60)
	assert_true(_slip() < 1.0, "al enderezar se recupera: %f" % _slip())
	_run(_input(1.0, 1.0, 0.0, true), 45)
	assert_true(_slip() > plain + 8.0, "el derrape con tecla abre más: %f" % _slip())


# Grados entre el frente del auto y su marcha.
func _slip() -> float:
	var forward: Vector3 = -Basis(_car.rotation).z
	return rad_to_deg(absf(Vector2(forward.x, forward.z).angle_to(
			Vector2(_car.linear_velocity.x, _car.linear_velocity.z))))


func test_state_stays_finite_and_replays_identically() -> void:
	for category: VehicleState.Category in [GROUND, AIR]:
		_start(category, Fixture.create_test_track())
		var random := RandomNumberGenerator.new()
		random.seed = 99
		var held: VehicleInput = _input()
		for index: int in 1800:
			if index % 20 == 0:
				held = _random_input(random)
			_simulation.step({0: held})
			var finite: bool = _car.position.is_finite() and _car.linear_velocity.is_finite() \
					and _car.angular_velocity.is_finite() and _car.rotation.is_finite()
			if not finite or not _car.rotation.is_normalized():
				assert_true(false, "estado inválido en el paso %d (%d)" % [index, category])
				break
		assert_true(true)

		var saved: VehicleState = _car.duplicate_state()
		var tick: int = _simulation.state.tick
		# Una cápsula recogida poco antes sigue en espera: también es parte del estado.
		var capsules: PackedInt32Array = _simulation.state.capsule_ticks.duplicate()
		var inputs: Array[VehicleInput] = []
		for index: int in 120:
			inputs.append(_random_input(random) if index % 20 == 0 else inputs[index - 1])
		for input: VehicleInput in inputs:
			_simulation.step({0: input})
		var first: String = _simulation.state.digest()
		_simulation.state.vehicles[0] = saved
		_simulation.state.tick = tick
		_simulation.state.capsule_ticks = capsules
		for input: VehicleInput in inputs:
			_simulation.step({0: input})
		assert_equal(_simulation.state.digest(), first, "repetición %d" % category)


func test_all_archetypes_complete_a_lap() -> void:
	var fixture: Fixture = Fixture.create_test_track()
	_fixture = fixture
	var track: TrackDefinition = fixture.track
	assert_true(track.length() > 1700.0 and track.length() < 2100.0,
			"longitud %f" % track.length())
	for category: VehicleState.Category in [GROUND, AIR]:
		var config: RaceConfig = RaceSetup.create(4, category)
		config.max_ticks = 1000000
		config.countdown_ticks = 0
		var simulation := RaceSimulation.new(config, fixture.world, track)
		simulation.start()
		var progress: Array[float] = [0.0, 0.0, 0.0, 0.0]
		var previous: Array[float] = []
		var lap_ticks: Array[int] = [0, 0, 0, 0]
		var respawned: Array[bool] = [false, false, false, false]
		for vehicle: VehicleState in simulation.state.vehicles:
			previous.append(track.closest_offset(vehicle.position))
		for tick: int in 3600:
			var inputs: Dictionary[int, VehicleInput] = {}
			for vehicle: VehicleState in simulation.state.vehicles:
				inputs[vehicle.id] = PathFollower.drive(vehicle, config.tuning_for(category),
						config.participants[vehicle.id].stats, track)
			simulation.step(inputs)
			for vehicle: VehicleState in simulation.state.vehicles:
				var offset: float = track.closest_offset(vehicle.position)
				progress[vehicle.id] += wrapf(offset - previous[vehicle.id],
						-track.length() * 0.5, track.length() * 0.5)
				previous[vehicle.id] = offset
				respawned[vehicle.id] = respawned[vehicle.id] or vehicle.respawn_ticks > 0
				if lap_ticks[vehicle.id] == 0 and progress[vehicle.id] >= track.length():
					lap_ticks[vehicle.id] = simulation.state.tick
			if not lap_ticks.has(0):
				break
		for index: int in 4:
			var label: String = "%s %s" % ["avión" if category == AIR else "auto",
					RaceSetup.ARCHETYPES[index]]
			assert_true(lap_ticks[index] > 0,
					"%s no completa la vuelta (%.0f)" % [label, progress[index]])
			assert_true(not respawned[index], "%s reaparece" % label)
			print("vuelta %-16s %.2f s (%.0f u)" % [
					label, lap_ticks[index] / 60.0, track.length()])


func _lateral(track: TrackDefinition) -> float:
	var offset: float = track.closest_offset(_car.position)
	var side: Vector3 = track.direction_at(offset).cross(Vector3.UP).normalized()
	return (_car.position - track.point_at(offset)).dot(side)


func test_slow_car_gets_over_the_ramp() -> void:
	_start(GROUND, Fixture.create_test_track())
	var track: TrackDefinition = _fixture.track
	var start: float = track.closest_offset(Vector3(41, 0, -41)) - 8.0
	VehicleMotion.place(_car, track.point_at(start), track.direction_at(start),
			_simulation.config.ground_tuning, _simulation.config.participants[0].stats,
			_fixture.world)
	_car.track_offset = start
	var fastest: float = 0.0
	for index: int in 600:
		var input: VehicleInput = _input(1.0 if _speed() < 5.0 else 0.0)
		_simulation.step({0: input})
		fastest = maxf(fastest, _speed())
	assert_true(fastest < 9.0, "iba rápido: %f" % fastest)
	assert_true(track.closest_offset(_car.position) > start + 30.0,
			"atascado a %f" % (track.closest_offset(_car.position) - start))
	assert_true(_car.grounded and _car.position.y < 1.4, "no baja: %f" % _car.position.y)


func test_car_stays_inside_the_track_with_turbo() -> void:
	_start(GROUND, Fixture.create_test_track())
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var held: VehicleInput = _input()
	var worst: float = 0.0
	var lowest: float = INF
	for index: int in 7200:
		if index % 30 == 0:
			held = _input(1.0, random.randf_range(-1.0, 1.0), 0.0, random.randf() < 0.3)
		_car.turbo_ticks = 60
		_simulation.step({0: held})
		var lateral: float = absf(_lateral(_fixture.track))
		var track: TrackDefinition = _fixture.track
		# Con turbo la rampa en diagonal puede lanzarlo por encima del muro, que no es
		# atravesarlo: se lo devuelve a la calzada.
		if lateral >= track.half_width and _car.position.y > track.point_at(
				_car.track_offset).y + TestTrack.WALL_HEIGHT:
			var at: float = _car.track_offset
			VehicleMotion.place(_car, track.point_at(at), track.direction_at(at),
					_simulation.config.ground_tuning, _simulation.config.participants[0].stats,
					_fixture.world)
			continue
		worst = maxf(worst, lateral)
		lowest = minf(lowest, _car.position.y)
	assert_true(worst < _fixture.track.half_width, "sale por un muro: %f" % worst)
	assert_true(lowest > 0.5, "atraviesa el suelo: %f" % lowest)


func test_no_category_crosses_walls_or_floor_with_turbo() -> void:
	for category: VehicleState.Category in [GROUND, AIR, VehicleState.Category.SPACE]:
		_start(category)
		_fixture.add_box(Vector3(0, 30, -100.25), Vector3(2000, 60, 0.5))
		var tuning: VehicleTuning = _simulation.config.tuning_for(category)
		var top: float = tuning.max_speed_for(_simulation.config.participants[0].stats) \
				* tuning.turbo_speed_factor
		var height: float = 1.15 if category == GROUND else tuning.min_height
		_car.flight_height = 0.0 if category == GROUND else height
		_place(Vector3(0, height, 0), Vector3(0, 0, -1), top)
		_car.cruise_speed = top if category == AIR else 0.0
		var deepest: float = 0.0
		var lowest: float = INF
		var down: VehicleInput = _input(1.0, 0.0, 0.0, false, -1.0)
		for index: int in 90:
			_car.turbo_ticks = 60
			_simulation.step({0: down})
			deepest = minf(deepest, _car.position.z)
			lowest = minf(lowest, _car.position.y)
		assert_true(deepest > -100.0, "%d atraviesa la pared: %f" % [category, deepest])
		assert_true(deepest < -95.0, "%d no llega: %f" % [category, deepest])
		assert_true(lowest > 0.5, "%d atraviesa el suelo: %f" % [category, lowest])
