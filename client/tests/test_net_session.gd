extends "res://tests/base_test.gd"
## Sala, carrera autoritativa, entradas, sustitución por bot y reconexión.

const Harness: GDScript = preload("res://tests/net_harness.gd")
const RaceHelper: GDScript = preload("res://tests/race_helper.gd")

var _net: Harness


func before_each() -> void:
	_net = Harness.new()


func after_each() -> void:
	_net.dispose()


func _reason_of(endpoint: Harness.Endpoint, message: NetProtocol.Message) -> int:
	var found: Array[PackedByteArray] = Harness.received(endpoint, message)
	return -1 if found.is_empty() else NetMessages.decode_reason(found[0])["reason"]


func _hello(secret: PackedByteArray = PackedByteArray(), version: int = NetProtocol.VERSION
		) -> PackedByteArray:
	return NetMessages.hello(secret, 0, 0, 0, version)


func test_other_version_is_rejected() -> void:
	var endpoint: Harness.Endpoint = _net.raw()
	_net.raw_send(endpoint, _hello(PackedByteArray(), NetProtocol.VERSION + 1))
	assert_equal(_reason_of(endpoint, NetProtocol.Message.REJECT),
			NetProtocol.Reason.VERSION_MISMATCH, "motivo")
	assert_true(_net.server.seats.is_empty(), "sin lugar")


func test_lobby_colors_full_and_start() -> void:
	_net.server.participants = 2
	var first: Harness.Player = _net.join(0, 5)
	var second: Harness.Player = _net.join(1, 5)
	_net.run(3)
	assert_equal([first.client.my_id, second.client.my_id], [0, 1], "lugares")
	assert_equal(_net.server.seats[0].color, 5, "color pedido")
	assert_equal(_net.server.seats[1].color, 0, "color repetido")
	var third: Harness.Player = _net.join()
	_net.run(3)
	assert_equal(third.reason, "server_full", "sala llena")
	first.client.set_ready(true)
	_net.run(5)
	assert_equal(_net.server.phase, NetServer.Phase.LOBBY, "falta uno listo")
	second.client.set_ready(true)
	_net.run(5)
	assert_equal(_net.server.phase, NetServer.Phase.RACE, "carrera")
	assert_equal(first.client.status, NetClient.Status.RACING, "cliente en carrera")
	var late: Harness.Player = _net.join()
	_net.run(3)
	assert_equal(late.reason, "race_in_progress", "carrera en curso")


func test_minimum_players_and_bots_fill_the_race() -> void:
	_net.server.min_players = 2
	var first: Harness.Player = _net.join()
	_net.run(3)
	first.client.set_ready(true)
	_net.run(10)
	assert_equal(_net.server.phase, NetServer.Phase.LOBBY, "faltan jugadores")
	_net.server.min_players = 1
	_net.run(3)
	assert_equal(first.client.state.vehicles.size(), 4, "participantes")
	for id: int in 4:
		assert_equal(_net.server.simulation.is_bot(id), id != 0, "bot %d" % id)
	assert_true(not _net.server.simulation.config.participants[0].is_bot, "configuración")


func test_race_reaches_result_and_returns_to_lobby() -> void:
	_net.server.finish_countdown_ticks = 60
	_net.start_race(2)
	_net.server.simulation.config.max_ticks = 400
	_net.players[0].input.throttle = 1.0
	_net.run(450)
	assert_equal(_net.server.phase, NetServer.Phase.LOBBY, "sala")
	for player: Harness.Player in _net.players:
		assert_equal(player.rows.size(), 4, "resultado")
		assert_equal(player.client.status, NetClient.Status.LOBBY, "cliente en la sala")
		assert_true(RaceHelper.count(player.events, RaceEvent.Type.COUNTDOWN_ENDED) == 1, "evento")
	assert_equal(_net.server.seats.size(), 2, "mismos jugadores")


func test_client_clock_and_inputs_arrive_in_time() -> void:
	_net.start_race(1)
	var player: Harness.Player = _net.players[0]
	player.input.throttle = 1.0
	_net.run(300)
	assert_true(player.client.margin >= 1 and player.client.margin <= 8,
			"margen %d" % player.client.margin)
	var before: int = _net.server.missed_inputs
	_net.run(120)
	assert_equal(_net.server.missed_inputs, before, "sin pérdidas")
	assert_true(_net.server.simulation.state.vehicles[0].linear_velocity.length() > 10.0,
			"acelera")
	assert_true(player.client.input_at(player.client.local_tick - 100) != null, "historial")
	assert_true(player.client.own_state.position.distance_to(
			_net.server.simulation.state.vehicles[0].position) < 2.0, "estado propio")


func test_input_queue_late_duplicate_early_and_missing() -> void:
	var queue := NetInputQueue.new()
	var press := VehicleInput.new()
	press.use_powerup = true
	press.respawn = true
	press.throttle = 1.0
	assert_equal(queue.push(11, press, 10), NetInputQueue.Status.STORED, "a tiempo")
	assert_equal(queue.push(11, press, 10), NetInputQueue.Status.DUPLICATE, "duplicada")
	assert_equal(queue.push(10 + NetInputQueue.MAX_AHEAD + 1, press, 10),
			NetInputQueue.Status.TOO_EARLY, "adelantada")
	assert_equal(queue.push(9, press, 10), NetInputQueue.Status.LATE, "tardía")
	assert_equal(queue.push(9, press, 10), NetInputQueue.Status.DUPLICATE, "tardía repetida")
	assert_equal(queue.late, 1, "tardías")
	assert_true(queue.take(11, false).use_powerup, "la pulsación llega")
	var repeated: VehicleInput = queue.take(12, false)
	assert_equal([repeated.throttle, repeated.use_powerup, repeated.respawn], [1.0, false, false],
			"repetida sin botones de un solo uso")
	assert_true(queue.take(13, true).use_powerup, "sin soltar lo que ya se mantiene")
	assert_equal(queue.missed, 2, "perdidas")


func test_one_powerup_use_per_press_despite_loss() -> void:
	_net.start_race(1)
	var player: Harness.Player = _net.players[0]
	_net.run(60)
	player.endpoint.random.seed = 3
	# Un 30 % de los paquetes se pierde; la redundancia cubre casi todo.
	player.endpoint.loss = 0.3
	var presses: int = 8
	for press: int in presses:
		_net.server.simulation.state.vehicles[0].inventory = PackedInt32Array([2])
		player.input.use_powerup = true
		_net.run(40)
		player.input.use_powerup = false
		_net.run(30)
	assert_equal(_net.server.simulation.state.vehicles[0].inventory.size(), 0, "usado")
	assert_equal(RaceHelper.count(player.events, RaceEvent.Type.POWERUP_USED, 0), presses, "un uso por pulsación")


func test_silence_hands_over_to_bot_and_reconnect_restores() -> void:
	_net.start_race(2)
	var player: Harness.Player = _net.players[0]
	player.input.throttle = 1.0
	_net.run(120)
	var simulation: RaceSimulation = _net.server.simulation
	_net.set_cut(player, true)
	_net.run(170)
	assert_true(not simulation.is_bot(0), "antes de 3 s")
	var position: Vector3 = simulation.state.vehicles[0].position
	_net.run(20)
	assert_true(simulation.is_bot(0), "a los 3 s")
	# 20 pasos a la máxima del auto son 30 u.
	assert_true(simulation.state.vehicles[0].position.distance_to(position) < 37.5, "sin saltos")
	_net.run(300)
	var secret: PackedByteArray = _net.server.seats[0].secret
	_net.set_cut(player, false)
	_net.run(2)
	while not player.client.online:
		_net.run(1)
	assert_equal(player.client.reconnections, 1, "reconectado")
	assert_equal(_net.server.seats[0].secret, secret, "mismo lugar")
	_net.run(60)
	assert_true(not simulation.is_bot(0), "recupera el control")
	# El estado recibido coincide con el del servidor dentro de la cuantización.
	var client: NetClient = player.client
	_net.run(simulation.state.tick % 2)
	player.client.update(0.0)
	assert_equal(client.state.tick, simulation.state.tick, "mismo paso")
	for id: int in 4:
		var real: VehicleState = simulation.state.vehicles[id]
		var seen: VehicleState = client.state.vehicles[id]
		var slack: float = 0.015
		assert_true(seen.position.distance_to(real.position) < slack, "posición %d" % id)
		assert_equal(seen.checkpoints_passed, real.checkpoints_passed, "controles")
		assert_equal(seen.integrity, real.integrity, "integridad")


func test_full_state_on_reconnect_matches_server() -> void:
	_net.start_race(1)
	_net.players[0].input.throttle = 1.0
	_net.run(200)
	var secret: PackedByteArray = _net.server.seats[0].secret
	var endpoint: Harness.Endpoint = _net.raw()
	endpoint.send(1, NetProtocol.CHANNEL_CONTROL, _hello(secret))
	_net.server.poll()
	var states: Array[PackedByteArray] = Harness.received(endpoint, NetProtocol.Message.STATE)
	assert_equal(states.size(), 1, "estado completo")
	var packet: Dictionary = NetStateCodec.decode(states[0], PackedInt32Array([0, 0, 0, 0]))
	var state: RaceState = _net.server.simulation.state
	assert_equal(packet["tick"], state.tick, "paso")
	assert_equal(packet["vehicles"][0].position, state.vehicles[0].position, "propio exacto")
	for id: int in [1, 2, 3]:
		assert_true(packet["vehicles"][id].position.distance_to(state.vehicles[id].position)
				< 0.015, "rival %d" % id)


func test_second_peer_with_same_secret_replaces_first() -> void:
	var first: Harness.Endpoint = _net.raw()
	_net.raw_send(first, _hello())
	var secret: PackedByteArray = _net.server.seats[0].secret
	first.poll()
	var second: Harness.Endpoint = _net.raw()
	_net.raw_send(second, _hello(secret))
	assert_equal(_reason_of(first, NetProtocol.Message.GOODBYE), NetProtocol.Reason.REPLACED,
			"primero")
	assert_equal(_net.server.seats.size(), 1, "un lugar")
	assert_equal(_net.server.seats[0].peer, second.id, "segundo")


func test_wrong_secret_and_expired_reservation() -> void:
	var wrong := PackedByteArray()
	wrong.resize(NetProtocol.SECRET_SIZE)
	var endpoint: Harness.Endpoint = _net.raw()
	_net.raw_send(endpoint, _hello(wrong))
	assert_equal(_reason_of(endpoint, NetProtocol.Message.REJECT),
			NetProtocol.Reason.SESSION_EXPIRED, "secreto inválido")
	_net.start_race(2)
	_net.run(60)
	var simulation: RaceSimulation = _net.server.simulation
	simulation.config.max_ticks = 1000000
	var player: Harness.Player = _net.players[0]
	var secret: PackedByteArray = _net.server.seats[0].secret
	_net.set_cut(player, true)
	_net.run(NetProtocol.SILENCE_TICKS + NetProtocol.RESERVE_TICKS - 60)
	assert_true(_net.server.seats.has(0), "reservado a los 62 s")
	_net.run(120)
	assert_true(not _net.server.seats.has(0), "vencido")
	assert_true(simulation.is_bot(0), "el bot sigue")
	_net.set_cut(player, false)
	_net.run(200)
	assert_equal(player.client.reconnections, 0, "no vuelve")
	assert_true(player.reason in ["timeout", "session_expired"], player.reason)
	endpoint = _net.raw()
	_net.raw_send(endpoint, _hello(secret))
	assert_equal(_reason_of(endpoint, NetProtocol.Message.REJECT),
			NetProtocol.Reason.SESSION_EXPIRED, "secreto vencido")


func test_leaving_frees_the_seat() -> void:
	_net.start_race(2)
	_net.players[0].client.leave()
	_net.run(2)
	assert_true(not _net.server.seats.has(0), "lugar libre")
	assert_true(_net.server.simulation.is_bot(0), "bot")


func test_switching_to_bot_and_back_keeps_state() -> void:
	_net.start_race(2)
	var simulation: RaceSimulation = _net.server.simulation
	var position: Vector3 = simulation.state.vehicles[0].position
	var digest: String = simulation.state.digest()
	simulation.set_bot(0, true)
	assert_equal(simulation.state.vehicles[0].position, position, "sin salto")
	var copy: RaceState = simulation.state.duplicate_state()
	assert_equal(copy.digest(), simulation.state.digest(), "copia")
	assert_true(copy.digest() != digest, "el digest refleja el cambio")
	simulation.set_bot(0, false)
	assert_equal(simulation.state.digest(), digest, "vuelta atrás")


func test_garbage_never_breaks_the_server() -> void:
	_net.start_race(1)
	var random := RandomNumberGenerator.new()
	random.seed = 99
	var endpoint: Harness.Endpoint = null
	var joined: int = 0
	for index: int in 3000:
		if endpoint == null or not _net.hub.clients.has(endpoint.id):
			endpoint = _net.raw()
			joined += 1
		var data := PackedByteArray()
		data.resize(random.randi_range(0, 80))
		for at: int in data.size():
			data[at] = random.randi_range(0, 255)
		if not data.is_empty() and index % 2 == 0:
			data[0] = random.randi_range(1, 5)
		endpoint.send(1, random.randi_range(0, 2), data)
		_net.server.poll()
		if index % 50 == 0:
			_net.run(1)
	_net.run(10)
	assert_true(joined > 100, "se expulsa a quien insiste")
	assert_true(_net.server.invalid_packets > 2000, "inválidos contados")
	assert_equal(_net.server.seats.size(), 1, "el jugador sigue")
	assert_equal(_net.server.phase, NetServer.Phase.RACE, "la carrera sigue")


func test_flood_is_limited_and_kicked() -> void:
	var endpoint: Harness.Endpoint = _net.raw()
	_net.raw_send(endpoint, _hello())
	for index: int in 1200:
		endpoint.send(1, NetProtocol.CHANNEL_CONTROL,
				NetMessages.simple(NetProtocol.Message.KEEPALIVE))
	_net.server.poll()
	assert_true(_net.server.dropped_packets > 0, "descartados")
	assert_true(_net.server.seats.is_empty(), "expulsado")


func test_once_closes_after_the_race() -> void:
	_net.server.once = true
	_net.start_race(1)
	_net.server.simulation.config.max_ticks = 120
	_net.run(200)
	assert_true(_net.server.is_done(), "cerrado")
	assert_equal(_net.players[0].rows.size(), 4, "resultado")
	assert_equal(_net.players[0].reason, "server_closed", "motivo")


func test_abandoned_join_does_not_reserve_a_seat() -> void:
	var endpoint: Harness.Endpoint = _net.raw()
	_net.raw_send(endpoint, _hello())
	assert_equal(_net.server.seats.size(), 1, "lugar asignado")
	_net.run(NetProtocol.SILENCE_TICKS + 1)
	assert_true(_net.server.seats.is_empty(), "liberado sin esperar 60 s")
