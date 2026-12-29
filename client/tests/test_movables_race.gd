extends "res://tests/base_test.gd"
## Obstáculos sueltos dentro de la carrera (RF-86): simulación, red, bots y la Cocina.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const Harness: GDScript = preload("res://tests/net_harness.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const KitchenMovables: GDScript = preload("res://content/tracks/kitchen/kitchen_movables.gd")

var _fixture: Fixture
var _kitchen: Node3D


func after_each() -> void:
	if _fixture != null:
		_fixture.dispose()
	if _kitchen != null:
		_kitchen.free()


func _add(track: TrackDefinition, id: String, x: float, z: float) -> void:
	var def: MovableDef = load("res://content/movables/%s.tres" % id) as MovableDef
	track.movables.append(MovableSpot.new(def, Vector3(x, def.size.y * 0.5, z)))


func _flat_race(category: VehicleState.Category = Helper.GROUND) -> RaceSimulation:
	_fixture = Fixture.create_flat()
	_add(_fixture.track, "can", 0.0, -60.0)
	_add(_fixture.track, "milk", 1.0, -90.0)
	_add(_fixture.track, "sugar", -0.5, -120.0)
	var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
	Helper.place(simulation, 0, 10.0)
	return simulation


func _drive(simulation: RaceSimulation, ticks: int) -> Array[RaceEvent]:
	var input := VehicleInput.new()
	input.throttle = 1.0
	return Helper.run(simulation, ticks, {0: input})


func _kitchen_race(participants: int, bots: bool) -> RaceSimulation:
	_kitchen = (load("res://content/tracks/kitchen/kitchen.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_kitchen)
	var track: TrackDefinition = _kitchen.call("build")
	var config: RaceConfig = RaceSetup.create(participants, Helper.GROUND)
	config.countdown_ticks = 0
	config.laps = 1
	config.max_ticks = 1000000
	for participant: RaceParticipant in config.participants:
		participant.is_bot = bots
	var simulation := RaceSimulation.new(config, _kitchen.call("create_world"), track)
	simulation.start()
	return simulation


func test_hit_pushes_obstacle_warns_and_does_not_damage() -> void:
	var simulation: RaceSimulation = _flat_race()
	var events: Array[RaceEvent] = _drive(simulation, 240)
	var hits: int = Helper.count(events, RaceEvent.Type.MOVABLE_HIT, 0)
	assert_true(hits >= 2 and hits < 30, "avisos: %d" % hits)
	assert_true(simulation.state.movables[0].moved, "la lata no se movió")
	assert_equal(simulation.state.vehicles[0].integrity, VehicleState.MAX_INTEGRITY, "daño")


func test_plane_is_braked_by_a_frontal_hit() -> void:
	var simulation: RaceSimulation = _flat_race(Helper.AIR)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var movable: MovableState = simulation.state.movables[1]
	_drive(simulation, 30)
	var cruise: float = vehicle.cruise_speed
	movable.position = vehicle.position - Basis(vehicle.rotation).z * 2.5
	movable.moved = true
	_drive(simulation, 1)
	assert_true(vehicle.cruise_speed < cruise - 1.0, "crucero %f -> %f"
			% [cruise, vehicle.cruise_speed])


## La grilla solo ahorra comparaciones: el resultado es el de mirarlos a todos.
func test_grid_gives_the_same_result() -> void:
	var digests: Array[Array] = []
	for use_grid: bool in [false, true]:
		_fixture = Fixture.create_flat()
		for index: int in 24:
			_add(_fixture.track, ["can", "milk", "sugar"][index % 3],
					(index % 4 - 1.5) * 3.2, -40.0 - floori(index / 4.0) * 3.4)
		var spots: Array[MovableSpot] = _fixture.track.movables
		var states: Array[MovableState] = Movables.create(spots)
		for id: int in [0, 1, 2]:
			Movables.wake(states[id])
			states[id].linear_velocity = Vector3(6.0 * (id - 1), 0.0, -45.0)
		var seen: Array = []
		for tick: int in 180:
			Movables.step(states, spots, _fixture.world, SimClock.TICK_DELTA, [],
					_fixture.track.movable_grid() if use_grid else null)
		for state: MovableState in states:
			seen.append([state.position, state.rotation, state.moved])
		digests.append(seen)
		_fixture.dispose()
		_fixture = null
	assert_equal(digests[0], digests[1], "con y sin grilla")
	assert_true(digests[0].filter(func(item: Array) -> bool: return item[2]).size() > 3,
			"se movieron varios")


func test_digest_and_duplicate_include_obstacles() -> void:
	var simulation: RaceSimulation = _flat_race()
	var copy: RaceState = simulation.state.duplicate_state()
	assert_equal(copy.digest(), simulation.state.digest(), "copia")
	simulation.state.movables[0].position.x += 1.0
	assert_true(copy.digest() != simulation.state.digest(), "el digest no los incluye")
	assert_true(copy.movables[0].position != simulation.state.movables[0].position, "comparte")


func test_race_with_obstacles_is_deterministic() -> void:
	var digests: PackedStringArray = PackedStringArray()
	for run: int in 2:
		var simulation: RaceSimulation = _flat_race()
		_drive(simulation, 300)
		digests.append(simulation.state.digest())
		if run == 0:
			_fixture.dispose()
	assert_equal(digests[0], digests[1], "digest")


func test_missile_breaks_against_an_obstacle_and_pushes_it() -> void:
	var simulation: RaceSimulation = _flat_race()
	Helper.place(simulation, 0, 40.0)
	simulation.state.vehicles[0].inventory = PackedInt32Array([Helper.MISSILE])
	var input := VehicleInput.new()
	input.use_powerup = true
	Helper.run(simulation, 1, {0: input})
	var events: Array[RaceEvent] = Helper.run(simulation, 60)
	assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DESTROYED), 1, "destruido")
	assert_true(simulation.state.movables[0].moved, "sin empujón")


func test_state_packet_round_trip_and_size() -> void:
	var simulation: RaceSimulation = _flat_race()
	for index: int in 50:
		_add(_fixture.track, "can", 10.0 + index, 50.0)
	simulation.state.movables = Movables.create(_fixture.track.movables)
	for index: int in 30:
		var movable: MovableState = simulation.state.movables[index]
		Movables.wake(movable)
		movable.moved = true
		movable.linear_velocity = Vector3(100, -20, 3)
		movable.angular_velocity = Vector3(20, -3, 1)
	for index: int in range(30, 40):
		simulation.state.movables[index].moved = true
	for index: int in NetStateCodec.MAX_MISSILES:
		var missile := MissileState.new()
		missile.id = index
		simulation.state.missiles.append(missile)
	var data: PackedByteArray = NetStateCodec.encode(simulation.state, simulation.last_inputs,
			1, 0, 0)
	assert_true(data.size() <= NetStateCodec.MAX_STATE_BYTES, "tamaño %d" % data.size())
	var packet: Dictionary = NetStateCodec.decode(data, PackedInt32Array([0]))
	var received: Array[MovableState] = packet["movables"]
	var awake: int = 0
	var displaced: int = 0
	var home: int = 0
	for entry: MovableState in received:
		var original: MovableState = simulation.state.movables[entry.id]
		assert_equal([entry.sleeping, entry.moved], [original.sleeping, original.moved], "marcas")
		home += int(not entry.moved)
		displaced += int(entry.sleeping and entry.moved)
		if entry.moved:
			assert_true(entry.position.distance_to(original.position) < 0.05, "posición")
		if not entry.sleeping:
			awake += 1
			assert_true(entry.linear_velocity.distance_to(original.linear_velocity) < 0.05, "v")
			assert_true(entry.angular_velocity.distance_to(original.angular_velocity) < 0.4, "w")
	assert_true(awake > 0 and awake <= NetStateCodec.MAX_AWAKE and displaced == 2 and home == 2,
			"reparto %d %d %d" % [awake, displaced, home])


func test_checkpoints_of_twenty_laps_fit_in_the_packet() -> void:
	var simulation: RaceSimulation = Helper.create(_new_fixture(), 2)
	simulation.state.vehicles[1].checkpoints_passed = 24 * NetMessages.MAX_LAPS
	simulation.state.vehicles[0].checkpoints_passed = 24 * NetMessages.MAX_LAPS - 1
	var data: PackedByteArray = NetStateCodec.encode(simulation.state, simulation.last_inputs,
			1, 0, 0)
	var vehicles: Array[VehicleState] = NetStateCodec.decode(data,
			PackedInt32Array([0, 0]))["vehicles"]
	assert_equal(vehicles[1].checkpoints_passed, 480, "rival")
	assert_equal(vehicles[0].checkpoints_passed, 479, "propio")


func _new_fixture() -> Fixture:
	_fixture = Fixture.create_flat()
	return _fixture


func test_client_converges_after_losing_packets() -> void:
	var net: Harness = Harness.new(2)
	_add(net.fixture.track, "can", 1.0, -70.0)
	_add(net.fixture.track, "milk", -1.0, -110.0)
	_add(net.fixture.track, "orange", 0.5, -150.0)
	net.predict = true
	net.hub.delay = 4
	net.start_race(2)
	for player: Harness.Player in net.players:
		player.autopilot = true
		player.endpoint.loss = 0.2
		player.endpoint.random.seed = player.client.my_id + 5
	net.run(900)
	var server: Array[MovableState] = net.server.simulation.state.movables
	assert_true(server[0].moved or server[1].moved or server[2].moved, "nadie chocó")
	for player: Harness.Player in net.players:
		var client: Array[MovableState] = player.predictor.state.movables
		for index: int in server.size():
			var gap: float = client[index].position.distance_to(server[index].position)
			assert_true(gap < 0.5, "obstáculo %d a %f" % [index, gap])
	net.dispose()


func test_wing_hit_turns_the_plane_away() -> void:
	var simulation: RaceSimulation = Helper.create(_new_fixture(), 2, Helper.AIR)
	var a: VehicleState = Helper.place(simulation, 0, 100.0)
	var b: VehicleState = Helper.place(simulation, 1, 100.0, 4.0)
	var side: Vector3 = Basis(a.rotation).x
	b.linear_velocity -= side * 20.0
	var events: Array[RaceEvent] = []
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world, events)
	# b está a la derecha de a: a gira a la izquierda.
	assert_true((-Basis(a.rotation).z).dot(side) < -0.01, "gira hacia el golpe: %s"
			% [-Basis(a.rotation).z])


func test_kitchen_placement_leaves_room_to_pass() -> void:
	var track: TrackDefinition = _kitchen_race(1, false).track
	var count: int = track.movables.size()
	assert_true(count >= 145 and count <= 175, "cantidad %d" % count)
	var road: Array[Vector3] = []
	for spot: MovableSpot in track.movables:
		var radius: float = KitchenMovables.footprint(spot.def)
		var offset: float = track.closest_offset(spot.position)
		var lateral: float = (spot.position - track.point_at(offset)).dot(track.side_at(offset))
		assert_true(absf(lateral) - radius >= 1.9, "%s en la línea central" % spot.position)
		if KitchenMovables.TALL.has(String(spot.def.id)):
			assert_true(absf(lateral) >= 4.9, "alto cerca del eje: %f" % lateral)
		for capsule: CapsuleSpot in track.capsules:
			var apart: Vector3 = capsule.position - spot.position
			if absf(apart.y) < 3.0:
				assert_true(Vector2(apart.x, apart.z).length() >= 6.0 + radius - 0.1,
						"junto a una cápsula: %s" % spot.position)
		if absf(lateral) - radius < track.half_width:
			road.append(Vector3(offset, lateral, radius))
	for item: Vector3 in road:
		var blocks: Array[Vector2] = []
		for other: Vector3 in road:
			if absf(other.x - item.x) < other.z + item.z + 2.8:
				blocks.append(Vector2(other.y - other.z, other.y + other.z))
		blocks.sort()
		var edge: float = -track.half_width
		var gap: float = 0.0
		for block: Vector2 in blocks:
			gap = maxf(gap, block.x - edge)
			edge = maxf(edge, block.y)
		gap = maxf(gap, track.half_width - edge)
		assert_true(gap >= 7.0, "paso de %f en %f" % [gap, item.x])


func test_kitchen_obstacles_rest_on_their_support() -> void:
	var simulation: RaceSimulation = _kitchen_race(1, false)
	for movable: MovableState in simulation.state.movables:
		Movables.wake(movable)
	Helper.run(simulation, 600)
	for movable: MovableState in simulation.state.movables:
		var spot: MovableSpot = simulation.track.movables[movable.id]
		assert_true(movable.sleeping and not movable.moved
				and movable.position.distance_to(spot.position) < 0.2,
				"%s se movió de %s a %s" % [spot.def.id, spot.position, movable.position])


func test_bots_finish_a_kitchen_lap_with_obstacles() -> void:
	var simulation: RaceSimulation = _kitchen_race(4, true)
	for _tick: int in 6000:
		simulation.step({})
		if simulation.state.phase == RaceState.Phase.FINISHED:
			break
	for vehicle: VehicleState in simulation.state.vehicles:
		assert_true(vehicle.is_finished(), "bot %d no llega: %d controles"
				% [vehicle.id, vehicle.checkpoints_passed])
