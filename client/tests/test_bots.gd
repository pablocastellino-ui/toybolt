extends "res://tests/base_test.gd"
## Bots: carreras completas, repetición exacta, recuperación y uso de powerups.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

var _fixture: Fixture


func after_each() -> void:
	_fixture.dispose()


func _race(category: VehicleState.Category, race_seed: int,
		participants: int = 8) -> RaceSimulation:
	var config: RaceConfig = Helper.RaceSetup.create(participants, category, true)
	config.race_seed = race_seed
	config.laps = 1
	config.max_ticks = 6000
	config.finish_countdown_ticks = 0
	var simulation := RaceSimulation.new(config, _fixture.world, _fixture.track)
	simulation.start()
	return simulation


func _to_end(simulation: RaceSimulation) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	while simulation.state.phase != RaceState.Phase.FINISHED:
		events.append_array(simulation.step({}))
	return events


func test_full_race_is_deterministic() -> void:
	_fixture = Fixture.create_test_track()
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR,
			VehicleState.Category.SPACE]:
		var first: RaceSimulation = _race(category, 3)
		var events: Array[RaceEvent] = _to_end(first)
		var second: RaceSimulation = _race(category, 3)
		_to_end(second)
		assert_equal(second.state.digest(), first.state.digest(), "misma semilla")
		assert_equal(Helper.count(events, RaceEvent.Type.VEHICLE_FINISHED), 8, "llegan todos")
		assert_true(Helper.count(events, RaceEvent.Type.POWERUP_USED) > 3, "usan powerups")


func test_replay_from_duplicated_state() -> void:
	_fixture = Fixture.create_test_track()
	var simulation: RaceSimulation = _race(Helper.GROUND, 5)
	Helper.run(simulation, 900)
	var saved: RaceState = simulation.state.duplicate_state()
	assert_equal(saved.digest(), simulation.state.digest(), "copia igual")
	Helper.run(simulation, 600)
	var expected: String = simulation.state.digest()
	assert_true(saved.digest() != expected, "copia independiente")
	simulation.state = saved
	Helper.run(simulation, 600)
	assert_equal(simulation.state.digest(), expected, "repetición")


func test_bot_recovers_from_wall() -> void:
	_fixture = Fixture.create_flat()
	var simulation: RaceSimulation = _race(Helper.GROUND, 1, 1)
	_fixture.add_box(Vector3(0, 3, -110), Vector3(8, 6, 1))
	Helper.run(simulation, simulation.config.countdown_ticks)
	var vehicle: VehicleState = Helper.place(simulation, 0, 108.3)
	Helper.run(simulation, 900)
	assert_true(vehicle.track_offset > 130.0, "trabado en %f" % vehicle.track_offset)


func test_bot_fires_missile_at_rival_ahead() -> void:
	_fixture = Fixture.create_flat()
	var simulation: RaceSimulation = _race(Helper.GROUND, 1, 2)
	Helper.run(simulation, simulation.config.countdown_ticks)
	var shooter: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 130.0)
	shooter.inventory = PackedInt32Array([Helper.MISSILE])
	var events: Array[RaceEvent] = Helper.run(simulation, 60)
	assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_LAUNCHED, 0), 1, "dispara")
	assert_true(events[0].tick - simulation.config.countdown_ticks
			>= simulation.config.bot_difficulty.reaction_ticks, "tarda en reaccionar")


func _decide(powerup: int, own: float, rival: float) -> BotMemory:
	_fixture = Fixture.create_flat()
	var simulation: RaceSimulation = _race(Helper.GROUND, 1, 2)
	Helper.run(simulation, simulation.config.countdown_ticks)
	var vehicle: VehicleState = Helper.place(simulation, 0, own)
	Helper.place(simulation, 1, rival)
	RaceProgress.rank(simulation.state, simulation.track)
	vehicle.race_position = 1 if own > rival else 2
	simulation.state.vehicles[1].race_position = 3 - vehicle.race_position
	vehicle.inventory = PackedInt32Array([powerup])
	var memory := BotMemory.new()
	for index: int in 10:
		BotPowerups.decide(vehicle, memory, simulation.state, simulation.config, simulation.track)
		if memory.press:
			break
	return memory


func test_bot_aims_back_when_the_rival_is_behind() -> void:
	for powerup: int in [Helper.MISSILE, Helper.CANNON]:
		var memory: BotMemory = _decide(powerup, 150.0, 120.0)
		assert_true(memory.press and memory.aim_back, "atrás %d" % powerup)
		_fixture.dispose()
		memory = _decide(powerup, 120.0, 150.0)
		assert_true(memory.press and not memory.aim_back, "adelante %d" % powerup)
		_fixture.dispose()
	_fixture = Fixture.create_flat()


func test_bot_keeps_the_jump_jet_without_a_threat() -> void:
	assert_true(not _decide(Helper.JUMP, 100.0, 130.0).press, "sin amenaza")
	_fixture.dispose()
	assert_true(_decide(Helper.AIRSTRIKE, 100.0, 115.0).press, "bombardeo con rival delante")
