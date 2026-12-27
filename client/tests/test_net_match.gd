extends "res://tests/base_test.gd"
## Modo partida: pases, asientos, plazos, resultado para el GameHost y DTLS.

const Harness: GDScript = preload("res://tests/net_harness.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

var _net: Harness


func before_each() -> void:
	_net = Harness.new()
	# Las carreras no deben terminar solas mientras corren los plazos.
	_net.server.laps = 20


func after_each() -> void:
	_net.dispose()


func _reason_of(endpoint: Harness.Endpoint, message: NetProtocol.Message) -> int:
	var found: Array[PackedByteArray] = Harness.received(endpoint, message)
	return -1 if found.is_empty() else NetMessages.decode_reason(found[0])["reason"]


# Envía HELLO con esa credencial por una conexión nueva.
func _knock(credential: PackedByteArray) -> Harness.Endpoint:
	var endpoint: Harness.Endpoint = _net.raw()
	_net.raw_send(endpoint, NetMessages.hello(credential, 0, 0, 0))
	return endpoint


func _rejection(credential: PackedByteArray) -> int:
	return _reason_of(_knock(credential), NetProtocol.Message.REJECT)


# Partida de dos jugadores que ya corre.
func _start_match() -> Array[Harness.Player]:
	_net.open_match(2)
	var both: Array[Harness.Player] = [_net.enter(0, 1, 3), _net.enter(1, 2, 3)]
	_net.run(3)
	for player: Harness.Player in both:
		player.client.set_ready(true)
	_net.run(40)
	return both


func _statuses(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return row["status"])


func test_shared_samples() -> void:
	var path: String = ProjectSettings.globalize_path("res://") \
			.path_join("../backend/samples/ticket.json").simplify_path()
	assert_true(FileAccess.file_exists(path), "existe %s" % path)
	var sample: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var key: PackedByteArray = NetTicket.key_bytes(sample["ticketKey"])
	var match_id: PackedByteArray = NetTicket.uuid_bytes(sample["matchId"])
	assert_equal([key.size(), match_id.size()], [32, 16], "tamaños")
	var tickets: Array = sample["tickets"]
	assert_true(tickets.size() >= 2, "muestras")
	for entry: Dictionary in tickets:
		var seat: int = int(entry["seat"])
		var expires: int = int(entry["expires"])
		var expected: PackedByteArray = Marshalls.base64_to_raw(entry["ticket"])
		assert_equal(NetTicket.create(key, match_id, seat, expires), expected, "arma %d" % seat)
		assert_equal(NetTicket.verify(expected, key, match_id, 8, expires - 1), seat, "verifica")
		assert_equal(NetTicket.verify(expected, key, match_id, 8, expires), -1, "vencido")


func test_altered_expired_foreign_or_out_of_range_tickets() -> void:
	_net.open_match(2)
	var good: PackedByteArray = _net.ticket(1)
	# Asiento, vencimiento y firma.
	for at: int in [0, 1, 2, 3, 4, 5, 20, 36]:
		var altered: PackedByteArray = good.duplicate()
		altered[at] = altered[at] ^ 1
		assert_equal(_rejection(altered), NetProtocol.Reason.INVALID_TICKET, "byte %d" % at)
	var other: PackedByteArray = NetTicket.uuid_bytes("1f8fad5b-d9cb-469f-a165-70867728950e")
	assert_equal(_rejection(NetTicket.create(_net.ticket_key, other, 1, _net.unix_now + 60)),
			NetProtocol.Reason.INVALID_TICKET, "otra carrera")
	assert_equal(_rejection(_net.ticket(2)), NetProtocol.Reason.INVALID_TICKET, "fuera de rango")
	_net.unix_now += NetTicket.LIFETIME_SECONDS
	assert_equal(_rejection(good), NetProtocol.Reason.INVALID_TICKET, "vencido")
	assert_equal(_rejection(PackedByteArray()), NetProtocol.Reason.INVALID_TICKET,
			"sin credencial")
	assert_true(_net.logged("player_joined").is_empty(), "nadie entró")


func test_malformed_hello() -> void:
	_net.open_match(1)
	var good: PackedByteArray = NetMessages.hello(_net.ticket(0), 0, 0, 0)
	assert_true(good.size() <= NetServer.MAX_CLIENT_PACKET, "cabe")
	assert_equal(NetMessages.decode_hello(good)["ticket"], _net.ticket(0), "ida y vuelta")
	# Byte 7: tipo de credencial.
	var unknown: PackedByteArray = good.duplicate()
	unknown[7] = 3
	var padding: PackedByteArray = good.duplicate()
	padding[7] = NetProtocol.Credential.NONE
	var secret: PackedByteArray = good.duplicate()
	secret[7] = NetProtocol.Credential.SECRET
	for data: PackedByteArray in [unknown, padding, secret, good.slice(0, good.size() - 1),
			good + PackedByteArray([0])]:
		assert_true(NetMessages.decode_hello(data).is_empty(), "rechazado")
	var invalid: int = _net.server.invalid_packets
	_net.raw_send(_net.raw(), unknown)
	assert_equal(_net.server.invalid_packets, invalid + 1, "contado")


func test_direct_mode_rejects_tickets() -> void:
	var ticket := PackedByteArray()
	ticket.resize(NetTicket.SIZE)
	assert_equal(_rejection(ticket), NetProtocol.Reason.INVALID_TICKET, "sin partida")
	assert_true(_net.server.seats.is_empty(), "sin lugar")


func test_client_closes_on_bad_data_without_connecting() -> void:
	for data: Array in [["no es PEM", 37],
			["-----BEGIN CERTIFICATE-----\nbasura\n-----END CERTIFICATE-----\n", 37],
			[Harness.certificate(), 36]]:
		var client := NetClient.new()
		var reasons: Array[String] = []
		var opened: Array[bool] = []
		client.transport_factory = func() -> NetTransport:
			opened.append(true)
			return NetTransport.new()
		client.closed.connect(func(reason: String) -> void: reasons.append(reason))
		var ticket := PackedByteArray()
		ticket.resize(data[1])
		client.connect_to_match("127.0.0.1", 1, data[0], ticket, 0, 0)
		assert_equal(reasons, ["invalid_ticket"] as Array[String], "motivo")
		assert_true(opened.is_empty(), "sin conectar")


func test_client_closes_when_rejected_and_uses_renewed_ticket() -> void:
	_net.open_match(1)
	var old: PackedByteArray = _net.ticket(0)
	_net.unix_now += 200
	var expired: Harness.Player = _net.enter(0)
	expired.client.set_ticket(old)
	_net.run(3)
	assert_equal(expired.reason, "invalid_ticket", "vencido")
	var renewed: Harness.Player = _net.enter(0)
	_net.set_cut(renewed, true)
	_net.unix_now += 200
	renewed.client.set_ticket(_net.ticket(0))
	_net.set_cut(renewed, false)
	_net.run(150)
	assert_true(renewed.client.online, "entra con el renovado: %s" % renewed.reason)


func test_starts_when_every_seat_is_ready() -> void:
	_net.open_match(2)
	assert_equal(_net.server.seats.size(), 2, "asientos reservados")
	var second: Harness.Player = _net.enter(1, 2, 5)
	_net.run(3)
	assert_equal(second.client.my_id, 1, "asiento del pase")
	second.client.set_ready(true)
	_net.run(120)
	assert_equal(_net.server.phase, NetServer.Phase.LOBBY, "falta uno")
	var first: Harness.Player = _net.enter(0, 3, 5)
	_net.run(3)
	first.client.set_ready(true)
	_net.run(5)
	assert_equal(_net.server.phase, NetServer.Phase.RACE, "en carrera")
	var listed: Array = first.client.race_info["participants"]
	assert_equal([listed[0]["archetype"], listed[1]["archetype"]], [3, 2], "arquetipos")
	assert_equal([listed[0]["color"], listed[1]["color"]], [0, 5], "colores")


func test_starts_without_waiting_for_who_left() -> void:
	_net.open_match(2)
	var both: Array[Harness.Player] = [_net.enter(0, 1, 3), _net.enter(1, 2, 3)]
	_net.run(3)
	both[0].client.set_ready(true)
	_net.run(40)
	assert_equal(both[0].client.status, NetClient.Status.LOBBY, "falta el otro")
	both[1].client.leave()
	_net.run(40)
	assert_equal(both[0].client.status, NetClient.Status.RACING, "ya no hay a quién esperar")


func test_starts_at_thirty_seconds_and_late_player_takes_over_from_bot() -> void:
	_net.open_match(2)
	var first: Harness.Player = _net.enter(0, 1, 6)
	_net.run(1790)
	assert_equal(_net.server.phase, NetServer.Phase.LOBBY, "antes de 30 s")
	_net.run(20)
	assert_equal(_net.server.phase, NetServer.Phase.RACE, "a los 30 s sin estar listo")
	var simulation: RaceSimulation = _net.server.simulation
	assert_true(simulation.is_bot(1), "bot en su lugar")
	var listed: Dictionary = first.client.race_info["participants"][1]
	assert_equal([listed["archetype"], listed["color"], listed["player"]], [1, 1, true],
			"datos del bot")
	_net.run(600)
	var late: Harness.Player = _net.enter(1, 3, 7)
	late.input.throttle = 1.0
	_net.run(120)
	assert_equal(late.client.status, NetClient.Status.RACING, "entra en carrera")
	assert_equal(late.client.reconnections, 0, "no es una reconexión")
	assert_true(not simulation.is_bot(1), "toma el control")
	assert_equal(late.client.race_info["participants"][1]["archetype"], 1, "no cambia el auto")


func test_reservation_of_a_missing_seat_counts_from_the_start() -> void:
	_net.open_match(2)
	_net.enter(0)
	_net.run(1810)
	_net.run(NetProtocol.SILENCE_TICKS + NetProtocol.RESERVE_TICKS - 60)
	assert_true(_net.server.seats.has(1), "reservado")
	_net.run(120)
	assert_true(not _net.server.seats.has(1), "vencido")
	var gone: Array[Dictionary] = _net.logged("player_gone")
	assert_equal([gone.size(), gone[0]["seat"], gone[0]["status"]], [1, 1, "disconnected"], "aviso")
	assert_equal(_rejection(_net.ticket(1)), NetProtocol.Reason.SESSION_EXPIRED, "no vuelve")


func test_abandoned_at_sixty_seconds_without_players() -> void:
	_net.open_match(2)
	_net.run(3590)
	assert_true(_net.logged("match_result").is_empty(), "antes de 60 s")
	_net.run(20)
	var result: Array[Dictionary] = _net.logged("match_result")
	assert_equal([result.size(), result[0]["outcome"]], [1, "abandoned"], "resultado")
	var rows: Array = result[0]["players"]
	assert_equal(rows, [
		{"seat": 0, "position": 0, "finish_tick": -1, "status": "disconnected"},
		{"seat": 1, "position": 0, "finish_tick": -1, "status": "disconnected"}], "renglones")
	assert_true(_net.server.is_done(), "cerrado")
	assert_true(_net.logged("player_gone").is_empty(), "sin avisos")


func test_new_ticket_replaces_the_player_and_old_secret_dies() -> void:
	var both: Array[Harness.Player] = _start_match()
	var old_secret: PackedByteArray = _net.server.seats[0].secret
	var again: Harness.Player = _net.enter(0)
	_net.run(5)
	assert_equal(both[0].reason, "replaced", "el anterior")
	assert_equal(again.client.status, NetClient.Status.RACING, "el nuevo corre")
	assert_true(_net.server.seats[0].secret != old_secret, "secreto nuevo")
	assert_equal(_rejection(old_secret), NetProtocol.Reason.SESSION_EXPIRED, "secreto viejo")
	assert_equal(_net.logged("player_joined").size(), 2, "sin entrada repetida")


func test_reconnects_with_secret_and_with_ticket_after_losing_it() -> void:
	var both: Array[Harness.Player] = _start_match()
	var simulation: RaceSimulation = _net.server.simulation
	both[0].input.throttle = 1.0
	_net.set_cut(both[0], true)
	_net.run(400)
	assert_true(simulation.is_bot(0), "bot")
	# El pase ya venció: solo sirve el secreto.
	_net.unix_now += 500
	_net.set_cut(both[0], false)
	_net.run(200)
	assert_equal(both[0].client.reconnections, 1, "vuelve con el secreto")
	assert_true(not simulation.is_bot(0), "conduce")
	_net.set_cut(both[1], true)
	_net.run(400)
	both[1].client.leave()
	var fresh: Harness.Player = _net.enter(1)
	_net.run(60)
	assert_equal(fresh.client.status, NetClient.Status.RACING, "vuelve con pase")
	assert_true(_net.logged("player_gone").is_empty(), "nadie se fue")


func test_leaving_or_expiring_is_final() -> void:
	var both: Array[Harness.Player] = _start_match()
	var left_secret: PackedByteArray = _net.server.seats[0].secret
	both[0].client.leave()
	_net.run(3)
	assert_equal(_rejection(left_secret), NetProtocol.Reason.SESSION_EXPIRED, "secreto")
	var again: Harness.Player = _net.enter(0)
	_net.run(3)
	assert_equal(again.reason, "session_expired", "pase tras irse")
	var third: Harness.Player = _net.enter(1)
	_net.run(10)
	var secret: PackedByteArray = _net.server.seats[1].secret
	_net.set_cut(third, true)
	_net.run(NetProtocol.SILENCE_TICKS + NetProtocol.RESERVE_TICKS + 30)
	assert_equal(_rejection(secret), NetProtocol.Reason.SESSION_EXPIRED, "secreto vencido")
	var gone: Array = _net.logged("player_gone").map(
			func(entry: Dictionary) -> Array: return [entry["seat"], entry["status"]])
	assert_equal(gone, [[0, "left"], [1, "disconnected"]], "un aviso cada uno")
	var result: Array[Dictionary] = _net.logged("match_result")
	assert_equal([result.size(), result[0]["outcome"]], [1, "abandoned"], "todos se fueron")
	assert_equal(_statuses(result[0]["players"]), ["left", "disconnected"], "estados")


func test_everyone_leaving_ends_at_once() -> void:
	var both: Array[Harness.Player] = _start_match()
	both[0].client.leave()
	both[1].client.leave()
	_net.run(2)
	assert_equal(_net.logged("match_result")[0]["outcome"], "abandoned", "resultado")
	_net.run(NetServer.FLUSH_TICKS + 2)
	assert_true(_net.server.is_done(), "cerrado")


func test_kick_counts_as_left() -> void:
	_start_match()
	var endpoint: Harness.Endpoint = _knock(_net.ticket(0))
	for index: int in NetServer.MAX_INVALID:
		_net.raw_send(endpoint, PackedByteArray([99]))
	var gone: Array[Dictionary] = _net.logged("player_gone")
	assert_equal([gone.size(), gone[0]["status"]], [1, "left"], "expulsado")


func test_result_is_reported_at_once_and_waits_for_the_reconnecting() -> void:
	var both: Array[Harness.Player] = _start_match()
	var simulation: RaceSimulation = _net.server.simulation
	_net.set_cut(both[1], true)
	_net.run(200)
	simulation.config.max_ticks = simulation.state.tick + 5
	_net.run(10)
	var result: Array[Dictionary] = _net.logged("match_result")
	assert_equal([result.size(), result[0]["outcome"]], [1, "finished"], "de inmediato")
	var rows: Array = result[0]["players"]
	assert_equal(rows.size(), 2, "solo jugadores")
	assert_equal(_statuses(rows), ["finished", "finished"], "reservado: sigue en la partida")
	assert_true(rows[0]["position"] >= 1 and rows[0]["finish_tick"] == -1, "clasificación")
	assert_equal(both[0].rows.size(), 4, "conectado lo recibe")
	assert_true(not _net.server.is_done(), "espera")
	_net.set_cut(both[1], false)
	# Vuelve y, pasado el margen para vaciar conexiones, el servidor cierra.
	_net.run(300 + NetServer.FLUSH_TICKS)
	assert_equal(both[1].rows.size(), 4, "lo recibe al volver")
	assert_true(_net.server.is_done(), "cerrado")
	assert_equal(_net.logged("match_result").size(), 1, "una vez")


func test_result_statuses_of_gone_players() -> void:
	var both: Array[Harness.Player] = _start_match()
	var simulation: RaceSimulation = _net.server.simulation
	both[1].client.leave()
	_net.run(5)
	simulation.config.max_ticks = simulation.state.tick + 5
	_net.run(10)
	var result: Dictionary = _net.logged("match_result")[0]
	assert_equal(_statuses(result["players"]), ["finished", "left"], "estados")
	assert_equal(result["players"][1]["finish_tick"], -1, "lo del bot no cuenta")


# DTLS real en loopback: servidor y cliente hasta que se cumple la condición.
func _pump(server: NetEnetTransport, client: NetEnetTransport, inbox: Array[Dictionary],
		done: Callable, limit_msec: int = 3000) -> bool:
	var deadline: int = Time.get_ticks_msec() + limit_msec
	while Time.get_ticks_msec() < deadline:
		inbox.append_array(server.poll())
		for event: Dictionary in client.poll():
			event["client"] = true
			inbox.append(event)
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _packets(inbox: Array[Dictionary], from_client: bool) -> Array[Dictionary]:
	return inbox.filter(func(event: Dictionary) -> bool:
		return event["kind"] == NetTransport.Kind.PACKET and event.has("client") != from_client)


func _listen(server: NetEnetTransport, tls: TLSOptions) -> int:
	for attempt: int in 20:
		var port: int = 30000 + randi() % 20000
		if server.listen("127.0.0.1", port, 4, tls):
			return port
	return 0


func test_dtls_between_real_transports() -> void:
	var own: Array[String] = Harness.identity()
	var tls: TLSOptions = NetEnetTransport.server_tls(own[0], own[1])
	assert_true(tls != null, "PEM válidos")
	assert_true(NetEnetTransport.server_tls(own[0], "basura") == null, "clave inválida")
	var server := NetEnetTransport.new()
	var port: int = _listen(server, tls)
	assert_true(port > 0, "escucha")
	var certificate: X509Certificate = NetEnetTransport.parse_certificate(own[0])
	var payload := PackedByteArray()
	payload.resize(1000)
	# Dos veces: la reconexión usa una conexión DTLS nueva contra el mismo servidor.
	for attempt: int in 2:
		var client := NetEnetTransport.new()
		assert_true(client.connect_to("127.0.0.1", port, certificate), "configura")
		var inbox: Array[Dictionary] = []
		var connected: Callable = func() -> bool:
			return inbox.filter(func(event: Dictionary) -> bool:
				return event["kind"] == NetTransport.Kind.CONNECTED).size() == 2
		assert_true(_pump(server, client, inbox, connected), "conecta %d" % attempt)
		for event: Dictionary in inbox:
			client.pop_stats()
			if event.has("client"):
				client.send(event["peer"], NetProtocol.CHANNEL_CONTROL, payload)
		client.flush()
		assert_true(_pump(server, client, inbox,
				func() -> bool: return _packets(inbox, true).size() == 1), "llega")
		assert_equal(_packets(inbox, true)[0]["data"], payload, "contenido")
		var stats: Dictionary = client.pop_stats()
		assert_true(stats["sent_bytes"] < 500, "comprimido: %d" % stats["sent_bytes"])
		client.close()
	server.close()


func test_dtls_rejects_wrong_certificate_and_plain_clients() -> void:
	var own: Array[String] = Harness.identity()
	var server := NetEnetTransport.new()
	var port: int = _listen(server, NetEnetTransport.server_tls(own[0], own[1]))
	# Los intentos fallidos no deben registrarse como errores: la prueba fallaría.
	for certificate: X509Certificate in [
			NetEnetTransport.parse_certificate(Harness.identity()[0]), null]:
		var client := NetEnetTransport.new()
		client.connect_to("127.0.0.1", port, certificate)
		var inbox: Array[Dictionary] = []
		var connected: bool = _pump(server, client, inbox, func() -> bool:
			return inbox.any(func(event: Dictionary) -> bool:
				return event["kind"] == NetTransport.Kind.CONNECTED), 1500)
		client.close()
		assert_true(not connected, "no conecta %s" % ("sin cifrar" if certificate == null
				else "con otro certificado"))
	server.close()
