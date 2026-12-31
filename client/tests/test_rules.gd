extends "res://tests/base_test.gd"
## Cuenta regresiva, puntos de control, clasificación, llegada y reaparición.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

var _fixture: Fixture


func before_each() -> void:
	_fixture = Fixture.create_flat()
	_fixture.track.checkpoints = PackedFloat32Array([0.0, 600.0, 1200.0, 1800.0])


func after_each() -> void:
	_fixture.dispose()


func _throttle() -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = 1.0
	return input


# Recorre la curva teletransportando en tramos cortos, sin física.
func _walk(simulation: RaceSimulation, from: float, to: float,
		lateral: float = 0.0, height: float = 1.15) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	var track: TrackDefinition = simulation.track
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var steps: int = ceili(absf(to - from) / 4.0)
	for index: int in range(1, steps + 1):
		var offset: float = lerpf(from, to, float(index) / steps)
		vehicle.position = track.point_at(offset) + track.side_at(offset) * lateral \
				+ Vector3.UP * height
		vehicle.linear_velocity = track.direction_at(offset) \
				* (to - from) / steps / SimClock.TICK_DELTA
		RaceProgress.update(simulation.state, simulation.config, track, vehicle, events)
	return events


func _at_line(simulation: RaceSimulation) -> VehicleState:
	return Helper.place(simulation, 0, -4.0)


func test_countdown_holds_vehicles() -> void:
	var config: RaceConfig = Helper.RaceSetup.create(2, Helper.GROUND)
	var simulation := RaceSimulation.new(config, _fixture.world, _fixture.track)
	simulation.start()
	var start: Vector3 = simulation.state.vehicles[0].position
	var events: Array[RaceEvent] = Helper.run(simulation, 179, {0: _throttle()})
	assert_equal(simulation.state.phase, RaceState.Phase.COUNTDOWN, "fase")
	assert_equal(simulation.state.vehicles[0].position, start, "quieto")
	assert_true(events.is_empty(), "sin eventos")
	events = Helper.run(simulation, 1, {0: _throttle()})
	assert_equal(events[0].type, RaceEvent.Type.COUNTDOWN_ENDED, "fin de la cuenta")
	assert_equal(simulation.state.phase, RaceState.Phase.RUNNING, "corriendo")
	Helper.run(simulation, 30, {0: _throttle()})
	assert_true(simulation.state.vehicles[0].position.distance_to(start) > 1.0, "avanza")


func test_checkpoints_and_laps_in_order() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = _at_line(simulation)
	var events: Array[RaceEvent] = _walk(simulation, -4.0, 2396.0)
	assert_equal(vehicle.checkpoints_passed, 4, "meta y tres controles")
	assert_equal(RaceProgress.laps_completed(vehicle, simulation.track), 0, "vueltas")
	events = _walk(simulation, 2396.0, 2404.0)
	assert_equal(Helper.count(events, RaceEvent.Type.LAP_COMPLETED), 1, "evento de vuelta")
	assert_equal(RaceProgress.laps_completed(vehicle, simulation.track), 1, "una vuelta")
	_walk(simulation, 4.0, 4804.0)
	assert_equal(vehicle.finish_tick, simulation.state.tick, "llega tras tres vueltas")


func test_flying_at_the_ceiling_crosses_checkpoints() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, VehicleState.Category.SPACE)
	var vehicle: VehicleState = _at_line(simulation)
	_walk(simulation, -4.0, 2404.0, 0.0, simulation.config.space_tuning.max_height)
	assert_equal(vehicle.checkpoints_passed, 5, "todos los controles")
	assert_equal(RaceProgress.laps_completed(vehicle, simulation.track), 1, "una vuelta")


func test_skipped_checkpoint_does_not_count() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = _at_line(simulation)
	_walk(simulation, -4.0, 570.0)
	# Pasa el control a más de 100 u de la calzada.
	var events: Array[RaceEvent] = _walk(simulation, 570.0, 640.0, 110.0)
	events.append_array(_walk(simulation, 640.0, 1260.0))
	assert_equal(Helper.count(events, RaceEvent.Type.CHECKPOINT_MISSED), 1, "un solo aviso")
	assert_equal(vehicle.checkpoints_passed, 1, "no suma")
	assert_true(vehicle.checkpoint_missed, "marcado")
	assert_true(vehicle.must_return, "hay que volver por donde salió")
	_walk(simulation, 1260.0, 560.0)
	events = _walk(simulation, 560.0, 620.0)
	assert_equal(vehicle.checkpoints_passed, 2, "cuenta al volver")
	assert_true(not vehicle.checkpoint_missed, "aviso limpio")


func test_finish_line_back_and_forth_gives_no_lap() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = _at_line(simulation)
	var events: Array[RaceEvent] = _walk(simulation, -4.0, 8.0)
	for index: int in 3:
		events.append_array(_walk(simulation, 8.0, -8.0))
		events.append_array(_walk(simulation, -8.0, 8.0))
	assert_equal(vehicle.checkpoints_passed, 1, "solo la salida")
	assert_equal(Helper.count(events, RaceEvent.Type.LAP_COMPLETED), 0, "sin vueltas")


func test_wrong_way_counts_ticks() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0)
	_walk(simulation, 100.0, -400.0 + 100.0)
	assert_true(vehicle.wrong_way_ticks > 90, "cuenta %d" % vehicle.wrong_way_ticks)
	_walk(simulation, -300.0, -280.0)
	assert_equal(vehicle.wrong_way_ticks, 0, "se reinicia al corregir")


func test_track_crossing_over_itself() -> void:
	var track := TrackDefinition.new()
	track.curve = Curve3D.new()
	for point: Vector3 in [Vector3(0, 0, 0), Vector3(0, 0, -100), Vector3(50, 0, -100),
			Vector3(50, 8, -50), Vector3(-50, 8, -50), Vector3(-50, 0, 0), Vector3(0, 0, 0)]:
		track.curve.add_point(point)
	track.prepare()
	var lower: float = 50.0
	var upper: float = track.closest_offset(Vector3(0, 8, -50))
	var between := Vector3(0, 5, -50)
	assert_true(absf(track.closest_offset_near(between, lower) - lower) < 1.0, "tramo bajo")
	assert_true(absf(track.closest_offset_near(between, upper) - upper) < 1.0, "tramo alto")
	assert_true(upper - lower > 100.0, "son tramos distintos")


func test_ranking_order() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 5)
	var values: Array = [[1, 100.0], [2, 700.0], [2, 800.0], [1, 100.0], [13, 0.0]]
	for id: int in 5:
		var vehicle: VehicleState = Helper.place(simulation, id, values[id][1])
		vehicle.checkpoints_passed = values[id][0]
	simulation.state.vehicles[4].finish_tick = 50
	RaceProgress.rank(simulation.state, simulation.track)
	var order: Array[int] = []
	for vehicle: VehicleState in simulation.state.vehicles:
		order.append(vehicle.race_position)
	# Llegado, luego control, distancia y por último id.
	assert_equal(order, [4, 3, 2, 5, 1] as Array[int], "puestos")


func _finish_first(simulation: RaceSimulation) -> Array[RaceEvent]:
	simulation.config.laps = 1
	var vehicle: VehicleState = Helper.place(simulation, 0, -0.3)
	vehicle.checkpoints_passed = 4
	vehicle.linear_velocity = Vector3(0, 0, -30)
	return Helper.run(simulation, 1)


func test_finish_countdown_ends_race() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	simulation.config.finish_countdown_ticks = 100
	var events: Array[RaceEvent] = _finish_first(simulation)
	assert_equal(Helper.count(events, RaceEvent.Type.VEHICLE_FINISHED, 0), 1, "llegada")
	assert_equal(simulation.state.finish_deadline, 101, "plazo")
	assert_equal(simulation.state.vehicles[0].race_position, 1, "primero")
	Helper.run(simulation, 99)
	assert_equal(simulation.state.phase, RaceState.Phase.RUNNING, "antes del plazo")
	events = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.RACE_FINISHED), 1, "fin")
	assert_equal(simulation.state.vehicles[1].finish_tick, -1, "el otro no llegó")


func test_without_finish_countdown_waits_for_all() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	simulation.config.finish_countdown_ticks = 0
	_finish_first(simulation)
	Helper.run(simulation, 2000)
	assert_equal(simulation.state.phase, RaceState.Phase.RUNNING, "sigue esperando")
	var finished: VehicleState = simulation.state.vehicles[0]
	assert_true(finished.linear_velocity.length() > 5.0, "el llegado sigue conducido")
	assert_true(not finished.is_active(), "sin colisiones ni cápsulas")


func test_manual_respawn_goes_to_last_checkpoint() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 700.0)
	vehicle.checkpoints_passed = 2
	var request := VehicleInput.new()
	request.respawn = true
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {0: request})
	events.append_array(Helper.run(simulation, 120))
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 1, "aviso de inicio")
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWNED), 1, "aviso de fin")
	assert_true(absf(vehicle.track_offset - 600.0) < 0.5, "avance %f" % vehicle.track_offset)


func test_stuck_vehicle_respawns() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	_fixture.add_box(Vector3(0, 3, -110), Vector3(30, 6, 0.5))
	var vehicle: VehicleState = Helper.place(simulation, 0, 108.0)
	var events: Array[RaceEvent] = Helper.run(simulation, 200, {0: _throttle()})
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 1, "reaparece")
	assert_equal(vehicle.respawn_cause, VehicleState.RespawnCause.STUCK, "causa")


func test_no_stuck_respawn_without_input() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var events: Array[RaceEvent] = Helper.run(simulation, 600)
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 0, "quieto a propósito")


func test_wrecked_vehicle_returns_where_it_was() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 700.0)
	var events: Array[RaceEvent] = []
	Damage.apply_hit(simulation.state, simulation.track, vehicle, 100, -1, &"test", events)
	assert_equal(Helper.count(events, RaceEvent.Type.WRECKED), 1, "desarme")
	Helper.run(simulation, 120)
	assert_equal(vehicle.integrity, 100, "integridad")
	assert_true(absf(vehicle.track_offset - 700.0) < 0.5, "avance %f" % vehicle.track_offset)


func test_test_track_race_points_are_clear() -> void:
	var fixture: Fixture = Fixture.create_test_track()
	var track: TrackDefinition = fixture.track
	assert_true(track.checkpoints.size() >= 3 and track.checkpoints[0] == 0.0, "controles")
	assert_true(track.capsules.size() > 10, "cápsulas")
	for spot: CapsuleSpot in track.capsules:
		assert_true(not fixture.world.overlap_sphere(spot.position, 0.5).hit,
				"cápsula dentro de geometría: %s" % spot.position)
	# Cada punto de control admite la reaparición de los ocho vehículos.
	var simulation: RaceSimulation = Helper.create(fixture, 8)
	for index: int in track.checkpoints.size():
		for vehicle: VehicleState in simulation.state.vehicles:
			vehicle.checkpoints_passed = index + 1
			Respawn.begin(vehicle, VehicleState.RespawnCause.MANUAL, track)
		Helper.run(simulation, 120)
		for vehicle: VehicleState in simulation.state.vehicles:
			assert_true(vehicle.grounded and vehicle.position.y > 0.5, "sin suelo")
			for other: VehicleState in simulation.state.vehicles:
				if other.id > vehicle.id:
					assert_true(vehicle.position.distance_to(other.position) > 1.8,
							"superpuestos en el control %d" % index)
	fixture.dispose()
