extends "res://tests/base_test.gd"
## Predicción y corrección en el cliente.

const Harness: GDScript = preload("res://tests/net_harness.gd")

## Retraso por sentido: 4 pasos son unos 133 ms de ida y vuelta.
const DELAY: int = 4

var _net: Harness


func before_each() -> void:
	_net = Harness.new(2)
	_net.predict = true


func after_each() -> void:
	_net.dispose()


func _start(category: VehicleState.Category, delay: int = DELAY) -> Harness.Player:
	_net.server.category = category
	_net.hub.delay = delay
	var player: Harness.Player = _net.join()
	_net.run(3 + delay * 2)
	player.client.set_ready(true)
	_net.run(50 + delay * 2)
	return player


func _server_own(player: Harness.Player) -> VehicleState:
	return _net.server.simulation.state.vehicles[player.client.my_id]


# Corre guardando el vehículo del servidor en cada paso.
func _record(ticks: int, into: Dictionary[int, VehicleState],
		player: Harness.Player) -> void:
	for index: int in ticks:
		_net.run(1)
		if _net.server.simulation != null:
			into[_net.server.simulation.state.tick] = _server_own(player).duplicate_state()


# Mayor distancia entre lo predicho y lo que el servidor calculó en el mismo paso.
func _worst(player: Harness.Player, server: Dictionary[int, VehicleState],
		from: int, to: int) -> float:
	var worst: float = 0.0
	for tick: int in range(from, to):
		var mine: VehicleState = player.predictor._history.at(player.client.my_id, tick)
		if mine != null and server.has(tick):
			worst = maxf(worst, mine.position.distance_to(server[tick].position))
	return worst


# Acelera, derrapa, usa turbo, pasa por un pegamento y reaparece, forzando una
# repetición en cada tramo.
func _replays_like_server(category: VehicleState.Category) -> void:
	var player: Harness.Player = _start(category)
	var server: Dictionary[int, VehicleState] = {}
	var seen: Dictionary[String, bool] = {}
	player.input.throttle = 1.0
	_record(60, server, player)
	for stage: int in 5:
		match stage:
			0:
				player.input.drift = true
				player.input.steer = 0.6
			1:
				player.input.drift = false
				player.input.steer = -0.3
			2:
				_server_own(player).inventory.append(2)
				player.input.steer = 0.0
				_record(12, server, player)
				player.input.use_powerup = true
			3:
				player.input.use_powerup = false
				var patch := GluePatch.new()
				patch.owner_id = 1
				patch.powerup = 3
				var vehicle: VehicleState = _server_own(player)
				patch.position = vehicle.position + vehicle.linear_velocity * 0.25
				_net.server.simulation.state.glues.append(patch)
			4:
				player.input.respawn = true
				_record(3, server, player)
				player.input.respawn = false
		_record(20, server, player)
		# Obliga a repetir desde el próximo estado.
		var tick: int = player.client.own_state_tick + 2
		var entry: VehicleState = player.predictor._history.at(player.client.my_id, tick)
		if entry != null:
			entry.position += Vector3(0.5, 0.0, 0.0)
		var before: int = player.predictor.stats.corrections
		_record(30, server, player)
		assert_true(player.predictor.stats.corrections > before, "repitió en el tramo %d" % stage)
		var own: VehicleState = _server_own(player)
		seen["turbo"] = seen.get("turbo", false) or own.turbo_ticks > 0
		seen["slow"] = seen.get("slow", false) or own.slow_ticks > 0
		seen["respawn"] = seen.get("respawn", false) or own.respawn_ticks > 0
	_record(150, server, player)
	assert_true(seen.get("turbo", false), "hubo turbo")
	assert_true(seen.get("slow", false), "hubo pegamento")
	assert_true(seen.get("respawn", false), "hubo reaparición")
	var last: int = _net.server.simulation.state.tick
	assert_true(_worst(player, server, last - 60, last) < 0.05,
			"difiere %f" % _worst(player, server, last - 60, last))


func test_car_replay_matches_server() -> void:
	_replays_like_server(VehicleState.Category.GROUND)


func test_plane_replay_matches_server() -> void:
	_replays_like_server(VehicleState.Category.AIR)


func test_ship_replay_matches_server() -> void:
	_replays_like_server(VehicleState.Category.SPACE)


func test_no_corrections_for_a_dashing_ship() -> void:
	var player: Harness.Player = _start(VehicleState.Category.SPACE)
	_net.server.simulation.state.vehicles[1].position.y = -500.0
	player.input.throttle = 1.0
	for index: int in 4:
		player.input.drift = index % 2 == 0
		player.input.steer = 0.4 if index == 0 else -0.4
		_net.run(100)
	var report: Dictionary = player.predictor.stats.report()
	assert_true(report["visible"] <= 1, "correcciones visibles %d" % report["visible"])
	assert_true(report["own_error"]["mean"] < 0.02, "error %s" % report["own_error"])


func test_no_corrections_without_loss_or_contact() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	player.autopilot = true
	_net.server.simulation.state.vehicles[1].position.y = -500.0
	_net.run(400)
	var report: Dictionary = player.predictor.stats.report()
	assert_true(report["visible"] <= 1, "correcciones visibles %d" % report["visible"])
	assert_true(report["own_error"]["mean"] < 0.02, "error %s" % report["own_error"])


func test_converges_with_loss_and_latency() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	player.endpoint.random.seed = 3
	player.endpoint.loss = 0.02
	player.autopilot = true
	var server: Dictionary[int, VehicleState] = {}
	_record(500, server, player)
	var last: int = _net.server.simulation.state.tick
	var error: float = _worst(player, server, last - 30, last)
	assert_true(error < 0.3, "difiere %f" % error)


# Un rival quieto en el camino: la repetición del choque da lo mismo que el servidor.
func test_replayed_collision_matches_server() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	var rival: VehicleState = _net.server.simulation.state.vehicles[1]
	_net.server.simulation.set_bot(1, false)
	var own: VehicleState = _server_own(player)
	rival.position = own.position - Basis(own.rotation).z * 8.0
	rival.rotation = own.rotation
	rival.linear_velocity = Vector3.ZERO
	_net.run(20)
	player.input.throttle = 1.0
	var server: Dictionary[int, VehicleState] = {}
	var start: Vector3 = rival.position
	_record(70, server, player)
	assert_true(rival.position.distance_to(start) > 1.0, "hubo choque")
	# Repite todo el tramo del choque.
	var tick: int = player.client.own_state_tick + 2
	var entry: VehicleState = player.predictor._history.at(player.client.my_id, tick)
	entry.position += Vector3(0.5, 0.0, 0.0)
	_record(60, server, player)
	var last: int = _net.server.simulation.state.tick
	var error: float = _worst(player, server, last - 20, last)
	assert_true(error < 0.1, "difiere %f" % error)


func test_powerup_use_is_shown_once_and_undone_if_rejected() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	var id: int = player.client.my_id
	_server_own(player).inventory.append(2)
	_net.run(20)
	player.input.use_powerup = true
	_net.run(2)
	assert_true(player.predictor.state.vehicles[id].turbo_ticks > 0, "turbo al instante")
	_net.run(40)
	var uses: int = 0
	for event: RaceEvent in player.shown:
		uses += int(event.type == RaceEvent.Type.POWERUP_USED and event.vehicle_id == id)
	assert_equal(uses, 1, "un solo aviso de uso")
	# El servidor ya no tiene el objeto cuando llega la pulsación.
	player.input.use_powerup = false
	_net.run(200)
	_server_own(player).inventory.append(1)
	_net.run(20)
	_server_own(player).inventory.clear()
	player.input.use_powerup = true
	_net.run(2)
	assert_true(player.predictor.state.vehicles[id].bubble_ticks > 0, "burbuja predicha")
	_net.run(30)
	assert_equal(player.predictor.state.vehicles[id].bubble_ticks, 0, "se deshace")
	assert_equal(player.predictor.state.vehicles[id].inventory.size(), 0, "inventario")


# Canicas, gigante, imán y resorte propios se ven al instante y no provocan repeticiones.
func test_own_new_powerups_are_predicted_without_corrections() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	var id: int = player.client.my_id
	_net.server.simulation.state.vehicles[1].position.y = -500.0
	player.input.throttle = 1.0
	_net.run(60)
	for powerup: int in [9, 11, 7, 8]:
		# Recibir el objeto sí corrige: lo decide el servidor.
		_server_own(player).inventory.append(powerup)
		_net.run(30)
		var before: int = player.predictor.stats.corrections
		player.input.use_powerup = true
		_net.run(2)
		if powerup == 9:
			assert_equal(player.predictor.state.glues.size(), 6, "seis canicas al instante")
		if powerup == 11:
			assert_true(player.predictor.state.vehicles[id].giant_ticks > 0, "gigante al instante")
		player.input.use_powerup = false
		_net.run(40)
		if powerup == 9:
			assert_equal(player.predictor.state.glues.size(), 6, "sin duplicados")
		assert_equal(player.predictor.stats.corrections, before, "sin correcciones %d" % powerup)
	assert_true(player.predictor.state.vehicles[id].giant_ticks > 0, "sigue gigante")


func test_rivals_stop_accelerating_past_the_horizon() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND, 0)
	var config: RaceConfig = player.predictor.config
	var rival: VehicleState = player.predictor.state.vehicles[1].duplicate_state()
	rival.linear_velocity = Vector3(0.0, 0.0, -10.0)
	var input := VehicleInput.new()
	input.throttle = 1.0
	var limit: int = NetPredictionStep.RIVAL_HORIZON
	assert_equal(limit, SimClock.seconds_to_ticks(0.2), "200 ms")
	NetPredictionStep.move_rival(rival, input, limit + 1, config, _net.fixture.world,
			_net.fixture.track)
	assert_equal(rival.linear_velocity, Vector3(0.0, 0.0, -10.0), "sin acelerar")
	NetPredictionStep.move_rival(rival, input, limit, config, _net.fixture.world,
			_net.fixture.track)
	assert_true(rival.linear_velocity.length() > 10.0, "dentro del límite acelera")


func test_resyncs_after_reconnecting_mid_race() -> void:
	var player: Harness.Player = _start(VehicleState.Category.GROUND)
	player.autopilot = true
	_net.run(100)
	_net.set_cut(player, true)
	_net.run(400)
	assert_true(not player.client.online, "sin conexión")
	_net.set_cut(player, false)
	var server: Dictionary[int, VehicleState] = {}
	_record(300, server, player)
	assert_true(player.client.online, "reconectado")
	var last: int = _net.server.simulation.state.tick
	var error: float = _worst(player, server, last - 30, last)
	assert_true(error < 0.3, "difiere %f" % error)
	assert_true(player.predictor.state.tick >= last, "en el presente")


func test_event_filter_drops_predicted_events_once() -> void:
	var filter := NetEventFilter.new()
	filter.note(RaceEvent.new(100, RaceEvent.Type.COLLISION, 0, Vector3.ZERO, 9, 1))
	assert_true(filter.collided(1, 0, 110), "par ya avisado")
	assert_true(not filter.accept(
			RaceEvent.new(103, RaceEvent.Type.COLLISION, 1, Vector3.ZERO, 8, 0)), "repetido")
	assert_true(filter.accept(
			RaceEvent.new(103, RaceEvent.Type.COLLISION, 1, Vector3.ZERO, 8, 0)), "ya consumido")
