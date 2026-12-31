extends "res://tests/base_test.gd"
## Naves: flotación con inercia, esquiva, altura, powerups, red y bots.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const SPACE: VehicleState.Category = VehicleState.Category.SPACE

var _fixture: Fixture


func before_each() -> void:
	_fixture = Fixture.create_flat()


func after_each() -> void:
	_fixture.dispose()


func _input(throttle: float = 0.0, steer: float = 0.0, drift: bool = false,
		brake: float = 0.0) -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = throttle
	input.steer = steer
	input.drift = drift
	input.brake = brake
	return input


func _ship(offset: float = 20.0) -> RaceSimulation:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, SPACE)
	Helper.place(simulation, 0, offset)
	return simulation


func _forward_speed(vehicle: VehicleState) -> float:
	return vehicle.linear_velocity.dot(-Basis(vehicle.rotation).z)


func _height(simulation: RaceSimulation) -> float:
	var vehicle: VehicleState = simulation.state.vehicles[0]
	return vehicle.position.y - simulation.track.point_at(vehicle.track_offset).y


func _run(simulation: RaceSimulation, ticks: int, input: VehicleInput) -> void:
	Helper.run(simulation, ticks, {0: input})


func test_reaches_max_speed_at_hover_height() -> void:
	var simulation: RaceSimulation = _ship()
	var tuning: VehicleTuning = simulation.config.space_tuning
	_run(simulation, 220, _input(1.0))
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var maximum: float = tuning.max_speed_for(simulation.config.participants[0].stats)
	assert_true(absf(_forward_speed(vehicle) - maximum) < 1.0,
			"velocidad %f" % _forward_speed(vehicle))
	assert_true(absf(_height(simulation) - tuning.spawn_heights[0]) < 0.05,
			"altura %f" % _height(simulation))
	assert_true(not vehicle.grounded and not vehicle.falling, "flota")


func test_height_is_free_up_to_42() -> void:
	var simulation: RaceSimulation = _ship()
	var tuning: VehicleTuning = simulation.config.space_tuning
	assert_equal([tuning.min_height, tuning.max_height], [2.4, 42.0], "RF-99")
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var up := _input()
	up.pitch = 1.0
	var down := _input()
	down.pitch = -1.0
	var from: float = vehicle.flight_height
	_run(simulation, 30, up)
	assert_true(absf(vehicle.flight_height - from - tuning.climb_rate * 0.5) < 0.6,
			"sube mientras se mantiene: %f" % vehicle.flight_height)
	var kept: float = vehicle.flight_height
	var highest: float = 0.0
	for index: int in 60:
		_run(simulation, 1, _input())
		highest = maxf(highest, _height(simulation))
	assert_equal(vehicle.flight_height, kept, "al soltar conserva la altura")
	assert_true(absf(_height(simulation) - kept) < 0.2, "altura %f" % _height(simulation))
	assert_true(highest < kept + 0.7, "se pasa al soltar: %f" % highest)
	_run(simulation, 96, up)
	assert_equal(vehicle.flight_height, 42.0, "tope")
	assert_true(_height(simulation) > 40.0, "en 1,6 s: %f" % _height(simulation))
	_run(simulation, 120, down)
	assert_equal(vehicle.flight_height, 2.4, "a ras")
	assert_true(absf(_height(simulation) - 2.4) < 0.2, "altura %f" % _height(simulation))


func test_grid_spreads_over_the_heights() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 8, SPACE)
	for vehicle: VehicleState in simulation.state.vehicles:
		assert_equal(vehicle.flight_height, simulation.config.space_tuning.spawn_height(vehicle.id),
				"altura de salida")


func test_keeps_more_lateral_speed_and_brakes_longer_than_a_car() -> void:
	var lateral := PackedFloat32Array()
	var braked := PackedFloat32Array()
	for category: VehicleState.Category in [Helper.GROUND, SPACE]:
		var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
		var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
		_run(simulation, 30, _input())
		vehicle.linear_velocity = Vector3(15.0, 0.0, -40.0)
		_run(simulation, 12, _input())
		lateral.append(absf(vehicle.linear_velocity.x))
		vehicle.linear_velocity = Vector3(0.0, 0.0, -50.0)
		var from: float = vehicle.position.z
		for index: int in 240:
			if _forward_speed(vehicle) < 1.0:
				break
			_run(simulation, 1, _input(0.0, 0.0, false, 1.0))
		braked.append(from - vehicle.position.z)
	assert_true(lateral[1] > lateral[0] * 2.0, "inercia %s" % lateral)
	assert_true(braked[1] > braked[0] * 1.6, "frenada %s" % braked)


func test_dash_needs_a_press_and_waits() -> void:
	# Desde atrás de la meta, para tener toda la recta.
	var simulation: RaceSimulation = _ship(_fixture.track.curve.get_baked_length() - 390.0)
	var tuning: VehicleTuning = simulation.config.space_tuning
	var vehicle: VehicleState = simulation.state.vehicles[0]
	_run(simulation, 220, _input(1.0))
	var forward: float = _forward_speed(vehicle)
	_run(simulation, 1, _input(1.0, 0.1, true))
	assert_equal(vehicle.dash_ticks, 0, "sin volante no hay esquiva")
	_run(simulation, 1, _input(1.0))
	var x: float = vehicle.position.x
	_run(simulation, 1, _input(1.0, 0.5, true))
	assert_equal(vehicle.dash_ticks, tuning.dash_cooldown_ticks, "a la derecha")
	_run(simulation, 30, _input(1.0, 0.0, true))
	assert_true(vehicle.position.x - x > 5.0, "desplazamiento %f" % (vehicle.position.x - x))
	assert_true(absf(_forward_speed(vehicle) - forward) < 0.5,
			"avance %f de %f" % [_forward_speed(vehicle), forward])
	_run(simulation, tuning.dash_cooldown_ticks, _input(1.0, -0.5, true))
	assert_equal(vehicle.dash_ticks, 0, "mantener la tecla no repite")
	_run(simulation, 1, _input(1.0))
	_run(simulation, 1, _input(1.0, -0.5, true))
	assert_equal(vehicle.dash_ticks, -tuning.dash_cooldown_ticks, "a la izquierda")


func test_crosses_a_gap_without_falling() -> void:
	# Sin piso: como el hueco de un salto.
	_fixture.root.get_child(0).free()
	_fixture.track.fall_depth = 3.0
	var simulation: RaceSimulation = _ship()
	_run(simulation, 300, _input(1.0))
	var vehicle: VehicleState = simulation.state.vehicles[0]
	assert_true(not vehicle.falling and vehicle.respawn_ticks == 0, "no cae")
	assert_true(absf(_height(simulation) - simulation.config.space_tuning.spawn_heights[0]) < 0.05,
			"altura %f" % _height(simulation))


func test_rises_over_floor_above_the_curve() -> void:
	_fixture.add_box(Vector3(0, 1.0, -80), Vector3(20, 2, 30))
	var simulation: RaceSimulation = _ship()
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var highest: float = 0.0
	for index: int in 200:
		_run(simulation, 1, _input(1.0))
		highest = maxf(highest, vehicle.position.y)
	assert_true(highest > 3.0, "sube %f" % highest)
	assert_true(vehicle.position.z < -120.0, "pasa %f" % vehicle.position.z)


func test_ignores_the_surface() -> void:
	var end := PackedVector3Array()
	for surface: String in ["hard", "carpet"]:
		_fixture.dispose()
		_fixture = Fixture.create_flat(
				load("res://content/tracks/surfaces/%s.tres" % surface) as SurfaceProperties)
		var simulation: RaceSimulation = _ship()
		_run(simulation, 200, _input(1.0, 0.2))
		end.append(simulation.state.vehicles[0].position)
	assert_equal(end[1], end[0], "mismo recorrido")


func test_spring_jumps_and_comes_back() -> void:
	var simulation: RaceSimulation = _ship()
	var vehicle: VehicleState = simulation.state.vehicles[0]
	_run(simulation, 120, _input(1.0))
	var events: Array[RaceEvent] = []
	vehicle.inventory = PackedInt32Array([Helper.JUMP])
	var use: VehicleInput = _input(1.0)
	use.use_powerup = true
	_run(simulation, 1, use)
	var highest: float = 0.0
	for index: int in 150:
		_run(simulation, 1, _input(1.0))
		highest = maxf(highest, _height(simulation))
	var hover: float = simulation.config.space_tuning.spawn_heights[0]
	assert_true(highest - hover > 4.0 and highest - hover < 8.0, "salto %f" % (highest - hover))
	assert_true(absf(_height(simulation) - hover) < 0.1, "vuelve %f" % _height(simulation))


func test_respawn_clears_the_dash() -> void:
	var simulation: RaceSimulation = _ship()
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.dash_ticks = 50
	var respawn: VehicleInput = _input()
	respawn.respawn = true
	_run(simulation, 1, respawn)
	assert_equal(vehicle.dash_ticks, 0, "sin espera")
	_run(simulation, Respawn.TICKS, _input())
	assert_true(absf(_height(simulation) - simulation.config.space_tuning.spawn_heights[0]) < 0.05,
			"reaparece flotando %f" % _height(simulation))


func test_powerups_for_ships() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, SPACE)
	var config: RaceConfig = simulation.config
	assert_true(not config.powerups[Helper.NAPALM].allows(SPACE), "sin napalm")
	assert_true(config.powerups[Helper.SMOKE].allows(SPACE), "humo")
	assert_true(config.powerups[Helper.GUN].allows(SPACE), "metralla")
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0)
	var height: float = vehicle.position.y
	var events: Array[RaceEvent] = []
	Missiles.launch(simulation.state, config, _fixture.track, vehicle, Helper.MISSILE, events)
	var missile: MissileState = simulation.state.missiles[0]
	assert_true(not missile.hugs_ground and is_equal_approx(missile.height, height), "misil")
	vehicle.rotation = Basis.from_euler(Vector3(0.3, 0.0, 0.4)).get_rotation_quaternion()
	Mines.drop(simulation.state, config, _fixture.world, vehicle, Helper.MINES)
	for patch: HazardPatch in simulation.state.hazards:
		assert_true(is_equal_approx(patch.position.y, height), "mina a su altura")


func test_net_round_trip() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, SPACE)
	var vehicle: VehicleState = simulation.state.vehicles[1]
	vehicle.dash_ticks = -63
	vehicle.knock_velocity = Vector3(0.0, 20.0, 0.0)
	vehicle.angular_velocity = Vector3(0.0, 1.0, 0.0)
	var categories := PackedInt32Array([SPACE, SPACE])
	for own: int in [0, 1]:
		var packet: Dictionary = NetStateCodec.decode(NetStateCodec.encode(
				simulation.state, simulation.last_inputs, 1, own, 0), categories)
		var seen: VehicleState = packet["vehicles"][1]
		assert_equal(seen.dash_ticks, -63, "esquiva %d" % own)
		assert_equal(seen.knock_velocity.y, 20.0, "propulsor %d" % own)
		assert_equal(seen.angular_velocity.y, 1.0, "giro %d" % own)
	var info: PackedByteArray = NetMessages.hello(PackedByteArray(), SPACE, 0, 0)
	assert_true(info.size() > 0, "saludo")


func test_bot_dashes_from_a_missile_and_stays_on_the_road() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, SPACE)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0, 2.0)
	Helper.place(simulation, 1, 40.0)
	var missile := MissileState.new()
	missile.owner_id = 1
	missile.target_id = 0
	missile.position = vehicle.position + Vector3(0, 0, 10)
	simulation.state.missiles.append(missile)
	var side: int = BotSteering.dash_side(vehicle, simulation.state, simulation.config,
			_fixture.track, _fixture.world)
	assert_true(side != 0, "esquiva")
	Helper.place(simulation, 0, 100.0, _fixture.track.half_width - 3.0)
	missile.position = vehicle.position + Vector3(0, 0, 10)
	assert_equal(BotSteering.dash_side(vehicle, simulation.state, simulation.config,
			_fixture.track, _fixture.world), -1, "hacia adentro")


func test_bots_finish_a_lap_of_each_track() -> void:
	for id: String in shard(TrackRegistry.ids()):
		var node: Node3D = TrackRegistry.scene(id).instantiate()
		(Engine.get_main_loop() as SceneTree).root.add_child(node)
		var definition: TrackDefinition = node.call("build")
		var world: SimWorld = node.call("create_world")
		var config: RaceConfig = Helper.RaceSetup.create(4, SPACE, true)
		config.race_seed = 3
		config.laps = 1
		config.max_ticks = 9000
		config.finish_countdown_ticks = 0
		var simulation := RaceSimulation.new(config, world, definition)
		var events: Array[RaceEvent] = simulation.start()
		while simulation.state.phase != RaceState.Phase.FINISHED:
			events.append_array(simulation.step({}))
		assert_equal(Helper.count(events, RaceEvent.Type.VEHICLE_FINISHED), 4, "llegan en " + id)
		node.free()
