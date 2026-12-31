extends "res://tests/base_test.gd"


const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")

var _fixture: Fixture


func before_each() -> void:
	_fixture = Fixture.create_flat()


func after_each() -> void:
	_fixture.dispose()


func _create(race_seed: int = 7, participants: int = 8, max_ticks: int = 100) -> RaceSimulation:
	var config: RaceConfig = RaceSetup.create(participants, VehicleState.Category.GROUND)
	config.race_seed = race_seed
	config.max_ticks = max_ticks
	config.countdown_ticks = 10
	return RaceSimulation.new(config, _fixture.world, _fixture.track)


func _run(simulation: RaceSimulation, inputs: Dictionary[int, VehicleInput] = {}) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = simulation.start()
	# Margen sobre max_ticks para que un fallo no deje la prueba en bucle.
	for index: int in simulation.config.max_ticks + 10:
		events.append_array(simulation.step(inputs))
	return events


func test_config_validation() -> void:
	var config: RaceConfig = RaceSetup.create(16, VehicleState.Category.GROUND)
	assert_true(config.validate().is_empty(), "16 participantes")
	assert_true(RaceSetup.create(1, VehicleState.Category.AIR).validate().is_empty(), "1 aéreo")
	for participants: int in [0, 17]:
		assert_equal(RaceSetup.create(participants, VehicleState.Category.GROUND).validate().size(),
				1, "%d participantes" % participants)
	config = RaceSetup.create(0, VehicleState.Category.GROUND)
	config.max_ticks = 0
	assert_equal(config.validate().size(), 2, "ambos errores")
	config = RaceSetup.create(2, VehicleState.Category.GROUND)
	config.participants[1].stats = VehicleStats.new()
	config.participants[1].stats.speed = 6
	assert_equal(config.validate().size(), 1, "estadísticas inválidas")
	config = RaceSetup.create(1, VehicleState.Category.AIR)
	config.air_tuning = null
	assert_equal(config.validate().size(), 1, "sin ajuste")


func test_starting_grid() -> void:
	var simulation: RaceSimulation = _create()
	assert_equal(simulation.state.vehicles.size(), 8, "vehículos")
	var positions: Dictionary[Vector3, bool] = {}
	for index: int in simulation.state.vehicles.size():
		assert_equal(simulation.state.vehicles[index].id, index, "id")
		assert_equal(simulation.state.vehicles[index].integrity, 100, "integridad")
		positions[simulation.state.vehicles[index].position] = true
	assert_equal(positions.size(), 8, "posiciones distintas")


func test_race_finishes_at_max_ticks() -> void:
	var simulation: RaceSimulation = _create(7, 8, 100)
	assert_equal(simulation.state.phase, RaceState.Phase.WAITING, "antes de iniciar")
	assert_true(simulation.step({}).is_empty(), "step antes de start")
	assert_equal(simulation.state.tick, 0, "sin avanzar")
	var events: Array[RaceEvent] = simulation.start()
	assert_equal(events.size(), 1, "evento de inicio")
	assert_equal(events[0].type, RaceEvent.Type.RACE_STARTED, "tipo de inicio")
	assert_equal(events[0].tick, 0, "paso de inicio")
	assert_equal(events[0].vehicle_id, -1, "sin vehículo")
	assert_true(simulation.start().is_empty(), "segundo start")
	assert_equal(simulation.state.phase, RaceState.Phase.COUNTDOWN, "cuenta regresiva")
	for index: int in 99:
		for event: RaceEvent in simulation.step({}):
			assert_equal(event.type, RaceEvent.Type.COUNTDOWN_ENDED, "evento prematuro")
			assert_equal(event.tick, 10, "fin de la cuenta")
	assert_equal(simulation.state.phase, RaceState.Phase.RUNNING, "paso 99")
	events = simulation.step({})
	assert_equal(events.size(), 1, "evento de fin")
	assert_equal(events[0].type, RaceEvent.Type.RACE_FINISHED, "tipo de fin")
	assert_equal(events[0].tick, 100, "paso de fin")
	assert_equal(simulation.state.phase, RaceState.Phase.FINISHED, "fase")


func test_step_after_finished_does_nothing() -> void:
	var simulation: RaceSimulation = _create()
	_run(simulation)
	var digest: String = simulation.state.digest()
	assert_true(simulation.step({}).is_empty(), "sin eventos")
	assert_true(simulation.start().is_empty(), "no reinicia")
	assert_equal(simulation.state.tick, 100, "tick")
	assert_equal(simulation.state.digest(), digest, "digest")


func test_same_seed_and_inputs_same_digest() -> void:
	var first: RaceSimulation = _create()
	var second: RaceSimulation = _create()
	_run(first)
	_run(second)
	assert_equal(first.state.digest(), second.state.digest(), "digest")
	assert_equal(first.state.digest().length(), 64, "longitud SHA-256")


func test_unknown_input_ids_are_ignored() -> void:
	var expected: RaceSimulation = _create()
	var actual: RaceSimulation = _create()
	_run(expected)
	var inputs: Dictionary[int, VehicleInput] = {99: VehicleInput.new(), -5: VehicleInput.new()}
	_run(actual, inputs)
	assert_equal(actual.state.digest(), expected.state.digest(), "digest")


func test_digest_changes_with_every_field() -> void:
	var simulation: RaceSimulation = _create()
	var state: RaceState = simulation.state
	var vehicle: VehicleState = state.vehicles[5]
	var seen: Dictionary[String, bool] = {state.digest(): true}
	var changes: Array[Callable] = [
		func() -> void: state.tick += 1,
		func() -> void: state.phase = RaceState.Phase.FINISHED,
		func() -> void: vehicle.id = 42,
		func() -> void: vehicle.position.y += 0.5,
		func() -> void: vehicle.rotation = Quaternion(Vector3.UP, 0.5),
		func() -> void: vehicle.linear_velocity.x = 1.0,
		func() -> void: vehicle.angular_velocity.z = 1.0,
		func() -> void: vehicle.integrity = 75,
		func() -> void: vehicle.category = VehicleState.Category.AIR,
		func() -> void: vehicle.grounded = not vehicle.grounded,
		func() -> void: vehicle.drift_ticks = 5,
		func() -> void: vehicle.turbo_ticks = 5,
		func() -> void: vehicle.respawn_ticks = 5,
		func() -> void: vehicle.cruise_speed = 3.0,
		func() -> void: vehicle.knock_velocity.x = 1.0,
		func() -> void: vehicle.track_offset += 1.0,
		func() -> void: vehicle.checkpoints_passed += 1,
		func() -> void: vehicle.checkpoint_missed = true,
		func() -> void: vehicle.wrong_way_ticks = 5,
		func() -> void: vehicle.exit_offset = 5.0,
		func() -> void: vehicle.exit_saved = 5.0,
		func() -> void: vehicle.must_return = true,
		func() -> void: vehicle.race_position = 9,
		func() -> void: vehicle.finish_tick = 5,
		func() -> void: vehicle.stuck_ticks = 5,
		func() -> void: vehicle.respawn_offset = 5.0,
		func() -> void: vehicle.immunity_ticks = 5,
		func() -> void: vehicle.stagger_ticks = -5,
		func() -> void: vehicle.stagger_percent = 35,
		func() -> void: vehicle.smoke_ticks = 5,
		func() -> void: vehicle.tilt_ticks = -5,
		func() -> void: vehicle.gun_ticks = 5,
		func() -> void: vehicle.armor_ticks = 5,
		func() -> void: vehicle.slow_ticks = 5,
		func() -> void: vehicle.inventory.append(1),
		func() -> void: vehicle.use_held = true,
		func() -> void: state.rng_state += 1,
		func() -> void: state.finish_deadline = 50,
		func() -> void: state.capsule_ticks.append(3),
		func() -> void: state.missiles.append(MissileState.new()),
		func() -> void: state.missiles[0].position.x = 2.0,
		func() -> void: state.hazards.append(HazardPatch.new()),
		func() -> void: state.hazards[0].age_ticks = 2,
		func() -> void: state.bots[0] = BotMemory.new(),
		func() -> void: state.bots[0].reverse_ticks = 2,
		func() -> void: state.vehicles.pop_back(),
	]
	for index: int in changes.size():
		changes[index].call()
		var digest: String = state.digest()
		assert_true(not seen.has(digest), "el cambio %d no altera el digest" % index)
		seen[digest] = true


func test_global_random_does_not_affect_simulation() -> void:
	seed(1)
	var first: RaceSimulation = _create()
	_run(first)
	seed(999)
	randi()
	var second: RaceSimulation = _create()
	_run(second)
	assert_equal(first.state.digest(), second.state.digest(), "digest")
