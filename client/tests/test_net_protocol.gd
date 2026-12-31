extends "res://tests/base_test.gd"
## Ida y vuelta de cada mensaje y rechazo de datos mal formados.

const RaceHelper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

const CATEGORIES: PackedInt32Array = [0, 0, 0, 0]


func _input(throttle: float, steer: float, use: bool) -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = throttle
	input.brake = 1.0 - throttle
	input.steer = steer
	input.pitch = -steer
	input.drift = true
	input.use_powerup = use
	input.respawn = not use
	return input


func test_input_round_trip_and_limits() -> void:
	var inputs: Array[VehicleInput] = [_input(1.0, -1.0, true), _input(0.0, 1.0, false),
			_input(0.5, 0.0, true), _input(0.333, 0.7, false)]
	var packet: Dictionary = NetInputCodec.decode(NetInputCodec.encode(9, 500, inputs))
	assert_equal(packet["race"], 9, "carrera")
	assert_equal(packet["tick"], 500, "paso")
	var decoded: Array[VehicleInput] = packet["inputs"]
	assert_equal(decoded.size(), 4, "cantidad")
	for index: int in 4:
		assert_true(absf(decoded[index].throttle - inputs[index].throttle) <= 0.5 / 255.0, "acel.")
		assert_true(absf(decoded[index].steer - inputs[index].steer) <= 0.5 / 127.0, "giro")
		assert_equal(decoded[index].use_powerup, inputs[index].use_powerup, "usar")
		assert_equal(decoded[index].respawn, inputs[index].respawn, "reaparecer")
	assert_equal(decoded[0].steer, -1.0, "extremo")
	assert_equal(decoded[1].brake, 1.0, "extremo")
	var wild := VehicleInput.new()
	wild.throttle = NAN
	wild.steer = 40.0
	var quantized: VehicleInput = NetInputCodec.quantize(wild)
	assert_equal(quantized.throttle, 0.0, "NaN")
	assert_equal(quantized.steer, 1.0, "recorte")
	assert_equal(NetInputCodec.encode(1, 2, inputs).size(), 27, "tamaño")


func test_state_round_trip_within_quantization() -> void:
	var fixture: Fixture = Fixture.create_flat()
	var simulation: RaceSimulation = RaceHelper.create(fixture, 4)
	var events: Array[RaceEvent] = []
	var inputs: Dictionary[int, VehicleInput] = {0: _input(1.0, 0.3, false)}
	for id: int in [1, 2, 3]:
		simulation.set_bot(id, true)
	for index: int in 240:
		events.append_array(simulation.step(inputs))
	var state: RaceState = simulation.state
	state.vehicles[1].respawn_ticks = 40
	state.vehicles[1].respawn_cause = VehicleState.RespawnCause.FALL
	state.vehicles[2].inventory = PackedInt32Array([0, 3])
	state.vehicles[2].armor_ticks = 500
	state.vehicles[3].finish_tick = 200
	state.finish_deadline = 2000
	state.capsule_ticks = PackedInt32Array([0, 5, 0, 0, 0, 0, 0, 0, 3])
	Missiles.launch(state, simulation.config, fixture.track, state.vehicles[2], 0, events)
	var data: PackedByteArray = NetStateCodec.encode(state, simulation.last_inputs, 3, 0, -7)
	var packet: Dictionary = NetStateCodec.decode(data, CATEGORIES)
	assert_equal(packet["tick"], state.tick, "paso")
	assert_equal(packet["margin"], -7, "margen")
	assert_equal(packet["finish_deadline"], 2000, "cuenta final")
	assert_equal(packet["capsule_ticks"], PackedInt32Array([0, 1, 0, 0, 0, 0, 0, 0, 1]), "cápsulas")
	assert_equal(packet["missiles"].size(), 1, "misil")
	assert_equal(packet["missiles"][0].owner_id, 2, "dueño")
	var vehicles: Array[VehicleState] = packet["vehicles"]
	for index: int in [1, 2, 3]:
		var real: VehicleState = state.vehicles[index]
		var seen: VehicleState = vehicles[index]
		assert_true(seen.position.distance_to(real.position) < 0.015, "posición")
		assert_true(seen.linear_velocity.distance_to(real.linear_velocity) < 0.01, "velocidad")
		assert_true(seen.rotation.angle_to(real.rotation) < 0.006, "rotación")
		assert_true(absf(seen.track_offset - real.track_offset) < 0.07, "avance")
		assert_equal(seen.respawn_ticks, real.respawn_ticks, "reaparición")
		assert_equal(seen.inventory, real.inventory, "inventario")
		assert_equal(seen.armor_ticks, real.armor_ticks, "blindaje")
		assert_equal(seen.finish_tick, real.finish_tick, "llegada")
		assert_true(absf(packet["inputs"][index].steer - simulation.last_inputs[index].steer)
				< 0.01, "giro")
	# El bloque propio permite volver a simular sin diferencias.
	var own: VehicleState = vehicles[0]
	for name: String in ["position", "rotation", "linear_velocity", "angular_velocity",
			"track_offset", "drift_ticks", "immunity_ticks", "use_held", "grounded"]:
		assert_equal(own.get(name), state.vehicles[0].get(name), "propio " + name)
	var tuning: VehicleTuning = simulation.config.tuning_for(own.category)
	var expected: VehicleState = state.vehicles[0].duplicate_state()
	for index: int in 60:
		for vehicle: VehicleState in [own, expected]:
			GroundProfile.step(vehicle, inputs[0], tuning, simulation.config.participants[0].stats,
					fixture.world, fixture.track, SimClock.TICK_DELTA)
	assert_equal(own.position, expected.position, "resimulación")
	fixture.dispose()


func test_own_block_keeps_every_active_field() -> void:
	var vehicle := VehicleState.new()
	vehicle.position = Vector3(1.5, 2.25, -3.0)
	vehicle.rotation = Quaternion(Vector3.UP, 0.4)
	vehicle.category = VehicleState.Category.AIR
	vehicle.angular_velocity = Vector3(0.1, 0.2, 0.3)
	vehicle.cruise_speed = 21.123456789
	vehicle.flight_height = 27.123456789
	vehicle.knock_velocity = Vector3(1, 0, 1)
	vehicle.track_offset = 1234.56789
	vehicle.integrity = 25
	vehicle.drift_ticks = 7
	vehicle.turbo_ticks = 8
	vehicle.respawn_ticks = 9
	vehicle.respawn_cause = VehicleState.RespawnCause.STUCK
	vehicle.respawn_offset = 99.5
	vehicle.checkpoints_passed = 300
	vehicle.checkpoint_missed = true
	vehicle.wrong_way_ticks = 11
	vehicle.exit_offset = 987.654321
	vehicle.exit_saved = 31.25
	vehicle.must_return = true
	vehicle.race_position = 8
	vehicle.finish_tick = 100000
	vehicle.stuck_ticks = 12
	vehicle.stuck_anchor = Vector3(4, 5, 6)
	vehicle.immunity_ticks = 13
	vehicle.stagger_ticks = -21
	vehicle.stagger_percent = 35
	vehicle.smoke_ticks = 90
	vehicle.tilt_ticks = -120
	vehicle.gun_ticks = 50
	vehicle.flare_ticks = 170
	vehicle.strike_ticks = 350
	vehicle.armor_ticks = 14
	vehicle.slow_ticks = 15
	vehicle.slow_factor = 0.55
	vehicle.inventory = PackedInt32Array([2])
	vehicle.use_held = true
	var writer := NetWriter.new()
	NetStateCodec.write_own(writer, vehicle)
	var reader := NetReader.new(writer.data())
	var copy := VehicleState.new()
	copy.category = VehicleState.Category.AIR
	NetStateCodec.read_own(reader, copy)
	assert_true(reader.finished(), "longitud exacta")
	for property: Dictionary in vehicle.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			assert_equal(copy.get(property["name"]), vehicle.get(property["name"]),
					property["name"])


func test_new_vehicle_and_missile_fields_round_trip() -> void:
	var fixture: Fixture = Fixture.create_flat()
	var simulation: RaceSimulation = RaceHelper.create(fixture, 4)
	var state: RaceState = simulation.state
	state.vehicles[1].flare_ticks = 170
	state.vehicles[1].strike_ticks = 350
	state.vehicles[2].slow_ticks = 100
	state.vehicles[2].slow_factor = 0.8
	var events: Array[RaceEvent] = []
	Cannon.launch(state, simulation.config, state.vehicles[0], RaceHelper.CANNON, events, true)
	state.missiles[0].deflected = true
	state.missiles[0].direction = Vector3(0.0, 0.6, -0.8)
	Missiles.launch(state, simulation.config, fixture.track, state.vehicles[3],
			RaceHelper.MISSILE, events)
	var packet: Dictionary = NetStateCodec.decode(
			NetStateCodec.encode(state, simulation.last_inputs, 1, 0, 0), CATEGORIES)
	var vehicles: Array[VehicleState] = packet["vehicles"]
	assert_equal([vehicles[1].flare_ticks, vehicles[1].strike_ticks], [170, 350], "contadores")
	assert_equal([vehicles[2].slow_ticks, vehicles[2].slow_factor], [100, 0.8], "ralentización")
	var shell: MissileState = packet["missiles"][0]
	assert_equal([shell.hugs_ground, shell.backward, shell.deflected], [false, true, true], "obús")
	assert_true(shell.direction.distance_to(Vector3(0.0, 0.6, -0.8)) < 0.02, "rumbo del obús")
	var missile: MissileState = packet["missiles"][1]
	assert_equal([missile.hugs_ground, missile.backward, missile.deflected], [true, false, false],
			"misil")
	var deflected: RaceEvent = RaceEvent.new(3, RaceEvent.Type.MISSILE_DEFLECTED, 1,
			Vector3.ZERO, 7, 0, &"cannon")
	var decoded: Dictionary = NetEventCodec.decode_events(
			NetEventCodec.encode_events(1, [deflected] as Array[RaceEvent]))
	assert_equal(decoded["events"][0].type, RaceEvent.Type.MISSILE_DEFLECTED, "hecho")
	fixture.dispose()


func test_flight_height_round_trip() -> void:
	var fixture: Fixture = Fixture.create_flat()
	var simulation: RaceSimulation = RaceHelper.create(fixture, 4, VehicleState.Category.SPACE)
	var state: RaceState = simulation.state
	for id: int in 4:
		state.vehicles[id].flight_height = [2.4, 13.37, 28.0, 42.0][id]
	var packet: Dictionary = NetStateCodec.decode(NetStateCodec.encode(state,
			simulation.last_inputs, 1, 0, 0), PackedInt32Array([2, 2, 2, 2]))
	var vehicles: Array[VehicleState] = packet["vehicles"]
	assert_equal(vehicles[0].flight_height, 2.4, "propia exacta")
	for id: int in [1, 2, 3]:
		assert_true(absf(vehicles[id].flight_height - state.vehicles[id].flight_height)
				<= 0.5 / 256.0, "rival %d: %f" % [id, vehicles[id].flight_height])
	fixture.dispose()


func test_full_state_fits_the_packet() -> void:
	var fixture: Fixture = Fixture.create_flat()
	var categories := PackedInt32Array([1, 1, 1, 1, 1, 1, 1, 1])
	var simulation: RaceSimulation = RaceHelper.create(fixture, 8, VehicleState.Category.AIR)
	var state: RaceState = simulation.state
	for vehicle: VehicleState in state.vehicles:
		for counter: String in ["turbo_ticks", "armor_ticks", "slow_ticks", "flare_ticks",
				"strike_ticks", "smoke_ticks", "gun_ticks", "immunity_ticks"]:
			vehicle.set(counter, 90)
		vehicle.knock_velocity = Vector3.ONE
	state.capsule_ticks.resize(64)
	for index: int in MachineGun.MAX_LIVE:
		Missiles.launch(state, simulation.config, fixture.track, state.vehicles[index % 8],
				RaceHelper.MISSILE, [] as Array[RaceEvent])
	var data: PackedByteArray = NetStateCodec.encode(state, simulation.last_inputs, 1, 0, 0)
	assert_true(data.size() <= NetStateCodec.MAX_STATE_BYTES, "%d bytes" % data.size())
	print_verbose("estado lleno: %d bytes" % data.size())
	assert_true(not NetStateCodec.decode(data, categories).is_empty(), "válido")
	fixture.dispose()


func test_event_and_hazard_round_trip() -> void:
	var events: Array[RaceEvent] = [
		RaceEvent.new(10, RaceEvent.Type.HIT, 2, Vector3(1, 2, 3), 30, 7, &"guided_missile"),
		RaceEvent.new(11, RaceEvent.Type.RACE_STARTED),
	]
	var packet: Dictionary = NetEventCodec.decode_events(NetEventCodec.encode_events(4, events))
	assert_equal(packet["events"].size(), 2, "cantidad")
	var hit: RaceEvent = packet["events"][0]
	assert_equal([hit.tick, hit.type, hit.vehicle_id, hit.other_id, hit.value, hit.powerup],
			[10, RaceEvent.Type.HIT, 2, 7, 30, &"guided_missile"], "impacto")
	assert_equal(packet["events"][1].vehicle_id, -1, "sin vehículo")
	var patch := HazardPatch.new()
	patch.owner_id = 3
	patch.powerup = 3
	patch.position = Vector3(-5, 0, 5)
	patch.age_ticks = 700
	patch.affected = 0x8005
	var patches: Array[HazardPatch] = [patch]
	var hazards: Dictionary = NetEventCodec.decode_hazards(NetEventCodec.encode_hazards(4, patches))
	var seen: HazardPatch = hazards["hazards"][0]
	assert_equal([seen.owner_id, seen.powerup, seen.position, seen.age_ticks, seen.affected],
			[3, 3, Vector3(-5, 0, 5), 700, 0x8005], "trampa")


func test_strike_ticks_and_explosion_travel() -> void:
	var fixture: RefCounted = Fixture.create_flat()
	var simulation: RaceSimulation = RaceHelper.create(fixture, 2)
	for vehicle: VehicleState in simulation.state.vehicles:
		vehicle.strike_ticks = 137
		vehicle.flare_ticks = 42
	var categories := PackedInt32Array([RaceHelper.GROUND, RaceHelper.GROUND])
	var packet: Dictionary = NetStateCodec.decode(NetStateCodec.encode(simulation.state,
			simulation.last_inputs, 1, 0, 0), categories)
	for seen: VehicleState in packet["vehicles"]:
		assert_equal([seen.strike_ticks, seen.flare_ticks], [137, 42], "vehículo %d" % seen.id)
	var events: Array[RaceEvent] = [RaceEvent.new(5, RaceEvent.Type.EXPLOSION, 1,
			Vector3(3, 1, -2), 0, -1, &"airstrike")]
	var decoded: RaceEvent = NetEventCodec.decode_events(
			NetEventCodec.encode_events(1, events))["events"][0]
	assert_equal([decoded.type, decoded.vehicle_id, decoded.position, decoded.powerup],
			[RaceEvent.Type.EXPLOSION, 1, Vector3(3, 1, -2), &"airstrike"], "explosión")
	fixture.dispose()


func _secret() -> PackedByteArray:
	var secret := PackedByteArray()
	secret.resize(NetProtocol.SECRET_SIZE)
	secret.fill(0xAB)
	return secret


func _start_info() -> Dictionary:
	return {"race": 2, "track": "kitchen", "category": 1, "laps": 20, "countdown_ticks": 180,
			"max_ticks": 144000, "finish_countdown_ticks": 1800, "participants": [
				{"archetype": 3, "color": 7, "player": true},
				{"archetype": 0, "color": 0, "player": false}],
			"terrain": []}


func _lobby_entries() -> Array[Dictionary]:
	return [{"id": 7, "archetype": 3, "color": 7, "ready": true, "connected": false}]


func _rows() -> Array[Dictionary]:
	return [{"id": 1, "position": 8, "finish_tick": -1, "laps": 2, "checkpoints": 17, "bot": true}]


func test_session_messages_round_trip() -> void:
	var hello: Dictionary = NetMessages.decode_hello(NetMessages.hello(_secret(), 1, 2, 3))
	assert_equal(hello["secret"], _secret(), "secreto")
	assert_equal([hello["category"], hello["archetype"], hello["color"]], [1, 2, 3], "elección")
	assert_true(NetMessages.decode_hello(NetMessages.hello(PackedByteArray(), 0, 0, 0))["secret"]
			.is_empty(), "sin secreto")
	assert_equal(NetMessages.decode_hello(NetMessages.hello(_secret(), 0, 0, 0,
			NetProtocol.VERSION + 1)), {"version": NetProtocol.VERSION + 1}, "otra versión")
	assert_equal(NetMessages.decode_ready(NetMessages.ready(true)), {"ready": true}, "listo")
	var welcome: Dictionary = NetMessages.decode_welcome(
			NetMessages.welcome(7, _secret(), 1, 8, 2, true, "kitchen"))
	assert_equal([welcome["id"], welcome["participants"], welcome["resumed"]], [7, 8, true],
			"bienvenida")
	assert_equal(NetMessages.decode_reason(NetMessages.reject(NetProtocol.Reason.SERVER_FULL))
			["reason"], NetProtocol.Reason.SERVER_FULL, "rechazo")
	assert_equal(NetMessages.decode_lobby(NetMessages.lobby(_lobby_entries()))["players"],
			_lobby_entries(), "sala")
	assert_equal(NetMessages.decode_race_start(NetMessages.race_start(_start_info())),
			_start_info(), "inicio")
	assert_equal(NetMessages.decode_result(NetMessages.result(2, _rows()))["rows"], _rows(),
			"resultado")


# Cada decodificador con una muestra válida.
func _samples() -> Array[Array]:
	var fixture: Fixture = Fixture.create_flat()
	var simulation: RaceSimulation = RaceHelper.create(fixture, 4)
	simulation.step({})
	var inputs: Array[VehicleInput] = [VehicleInput.new(), VehicleInput.new()]
	var events: Array[RaceEvent] = [RaceEvent.new(5, RaceEvent.Type.WRECKED, 1)]
	Missiles.launch(simulation.state, simulation.config, fixture.track,
			simulation.state.vehicles[0], 0, events)
	var patches: Array[HazardPatch] = [HazardPatch.new()]
	var state: PackedByteArray = NetStateCodec.encode(simulation.state, simulation.last_inputs,
			1, 1, 2)
	fixture.dispose()
	return [
		[NetInputCodec.decode, NetInputCodec.encode(1, 10, inputs)],
		[NetStateCodec.decode.bind(CATEGORIES), state],
		[NetEventCodec.decode_events, NetEventCodec.encode_events(1, events)],
		[NetEventCodec.decode_hazards, NetEventCodec.encode_hazards(1, patches)],
		[NetMessages.decode_hello, NetMessages.hello(_secret(), 0, 1, 2)],
		[NetMessages.decode_ready, NetMessages.ready(true)],
		[NetMessages.decode_welcome, NetMessages.welcome(1, _secret(), 0, 4, 1, false, "test_track")],
		[NetMessages.decode_reason, NetMessages.goodbye(NetProtocol.Reason.KICKED)],
		[NetMessages.decode_lobby, NetMessages.lobby(_lobby_entries())],
		[NetMessages.decode_race_start, NetMessages.race_start(_start_info())],
		[NetMessages.decode_result, NetMessages.result(1, _rows())],
	]


func test_malformed_messages_are_rejected() -> void:
	for sample: Array in _samples():
		var decode: Callable = sample[0]
		var data: PackedByteArray = sample[1]
		assert_true(not decode.call(data).is_empty(), "%s válido" % decode.get_method())
		for length: int in data.size():
			assert_true(decode.call(data.slice(0, length)).is_empty(),
					"%s truncado a %d" % [decode.get_method(), length])
		var longer: PackedByteArray = data.duplicate()
		longer.append(0)
		assert_true(decode.call(longer).is_empty(), "%s alargado" % decode.get_method())
		var unknown: PackedByteArray = data.duplicate()
		unknown[0] = 200
		assert_true(decode.call(unknown).is_empty(), "%s tipo desconocido" % decode.get_method())


func test_non_finite_floats_are_rejected() -> void:
	var vehicle := VehicleState.new()
	for bad: float in [NAN, INF, -INF]:
		var writer := NetWriter.new()
		vehicle.position = Vector3(bad, 0, 0)
		NetStateCodec.write_own(writer, vehicle)
		var reader := NetReader.new(writer.data())
		NetStateCodec.read_own(reader, VehicleState.new())
		assert_true(reader.failed, "%s" % bad)


func test_random_bytes_never_break_decoders() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 20261226
	var samples: Array[Array] = _samples()
	var decoded: int = 0
	for round_index: int in 400:
		for sample: Array in samples:
			var data: PackedByteArray = (sample[1] as PackedByteArray).duplicate()
			if round_index % 2 == 0:
				# Muestra válida con unos pocos bytes alterados.
				for index: int in random.randi_range(1, 6):
					data[random.randi_range(1, data.size() - 1)] = random.randi_range(0, 255)
			else:
				data.resize(random.randi_range(0, 200))
				for index: int in data.size():
					data[index] = random.randi_range(0, 255)
				if not data.is_empty():
					data[0] = (sample[1] as PackedByteArray)[0]
			decoded += int(not (sample[0] as Callable).call(data).is_empty())
	assert_true(decoded < 400 * samples.size(), "se rechazaron datos al azar")
