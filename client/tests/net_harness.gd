extends RefCounted
## Red en memoria: un servidor y clientes reales, sin sockets ni tiempo real.

const Fixture: GDScript = preload("res://tests/track_fixture.gd")


class Endpoint:
	extends NetTransport

	var hub: Hub
	var id: int = 0
	var inbox: Array[Dictionary] = []
	## Corta solo a este cliente.
	var blocked: bool = false
	var connected: bool = false
	## Fracción de paquetes no confiables que se pierde; los confiables se reenviarían.
	var loss: float = 0.0
	var random: RandomNumberGenerator = RandomNumberGenerator.new()

	func poll() -> Array[Dictionary]:
		var result: Array[Dictionary] = inbox
		inbox = []
		return result

	func send(peer: int, channel: int, data: PackedByteArray) -> void:
		hub.deliver(self, peer, channel, data)

	func disconnect_peer(peer: int) -> void:
		hub.disconnect_link(self, peer)

	func close() -> void:
		if id != 0:
			hub.disconnect_link(self, 0)

	func rtt_msec(_peer: int) -> float:
		return hub.delay * 2.0 * 1000.0 / SimClock.TICK_RATE


class Hub:
	var server: Endpoint = Endpoint.new()
	var clients: Dictionary[int, Endpoint] = {}
	## Paquetes enviados, para contarlos o alterarlos.
	var blocked: bool = false
	var next_id: int = 1
	## Pasos que tarda cada paquete en llegar.
	var delay: int = 0
	var now: int = 0
	## [vencimiento, destino, evento], en orden de envío.
	var pending: Array[Array] = []

	func step() -> void:
		now += 1
		while not pending.is_empty() and pending[0][0] <= now:
			var item: Array = pending.pop_front()
			(item[1] as Endpoint).inbox.append(item[2])

	func _init() -> void:
		server.hub = self

	func open() -> Endpoint:
		var endpoint := Endpoint.new()
		endpoint.hub = self
		endpoint.id = next_id
		next_id += 1
		clients[endpoint.id] = endpoint
		establish()
		return endpoint

	## Completa las conexiones pendientes si la red lo permite.
	func establish() -> void:
		for endpoint: Endpoint in clients.values():
			if not endpoint.connected and not blocked and not endpoint.blocked:
				endpoint.connected = true
				server.inbox.append({"kind": NetTransport.Kind.CONNECTED, "peer": endpoint.id})
				endpoint.inbox.append({"kind": NetTransport.Kind.CONNECTED, "peer": 1})

	func deliver(from: Endpoint, peer: int, channel: int, data: PackedByteArray) -> void:
		var client: Endpoint = from if from != server else clients.get(peer)
		if client == null or not client.connected or blocked or client.blocked:
			return
		if channel != NetProtocol.CHANNEL_CONTROL and client.random.randf() < client.loss:
			return
		var to: Endpoint = client if from == server else server
		var event: Dictionary = {"kind": NetTransport.Kind.PACKET,
				"peer": 1 if from == server else client.id, "channel": channel, "data": data}
		if delay > 0:
			pending.append([now + delay, to, event])
		else:
			to.inbox.append(event)

	func disconnect_link(from: Endpoint, peer: int) -> void:
		var client: Endpoint = from if from != server else clients.get(peer)
		if client == null:
			return
		clients.erase(client.id)
		if not client.connected or blocked or client.blocked:
			return
		if from == server:
			client.inbox.append({"kind": NetTransport.Kind.DISCONNECTED, "peer": 1})
		else:
			server.inbox.append({"kind": NetTransport.Kind.DISCONNECTED, "peer": client.id})


class Player:
	var client: NetClient = NetClient.new()
	var endpoint: Endpoint
	var input: VehicleInput = VehicleInput.new()
	var events: Array[RaceEvent] = []
	var rows: Array = []
	var reason: String = ""
	var cut: bool = false
	## Solo si el arnés se creó con predicción.
	var predictor: NetPredictor = null
	## Conduce con PathFollower sobre lo predicho.
	var autopilot: bool = false
	## Hechos que mostraría la presentación.
	var shown: Array[RaceEvent] = []


## Partida de prueba: los datos del backend.
const MATCH_UUID: String = "0f8fad5b-d9cb-469f-a165-70867728950e"

## El mismo certificado para todas las pruebas: generar la clave tarda.
static var _certificate: String = ""

var ticket_key: PackedByteArray = PackedByteArray()
## Hora que ve el servidor para vencer los pases.
var unix_now: int = 1800000000
## Cada registro del servidor con sus datos, en orden.
var entries: Array[Dictionary] = []
var fixture: Fixture
var hub: Hub = Hub.new()
var server: NetServer
var players: Array[Player] = []
var log: Array[String] = []
## Crear un predictor por jugador al empezar la carrera.
var predict: bool = false


func _init(participants: int = 4) -> void:
	fixture = Fixture.create_flat()
	server = NetServer.new(hub.server, fixture.world, fixture.track)
	server.track_id = "test_track"
	server.participants = participants
	server.countdown_ticks = 30
	server.race_seed = 11
	server.logged.connect(func(event: String, data: Dictionary) -> void:
		log.append(event)
		var entry: Dictionary = {"event": event}
		entry.merge(data)
		entries.append(entry))


func dispose() -> void:
	# Rompe los ciclos de referencias para no dejar objetos al salir.
	for player: Player in players:
		player.predictor = null
		player.client = null
		player.endpoint = null
	players.clear()
	for connection: Dictionary in server.logged.get_connections():
		server.logged.disconnect(connection["callable"])
	hub.clients.clear()
	hub.pending.clear()
	hub.server.hub = null
	server = null
	fixture.dispose()


func join(archetype: int = 0, color: int = 0) -> Player:
	var player: Player = _new_player()
	player.client.connect_to("", 0, VehicleState.Category.GROUND, archetype, color)
	return player


## Pone el servidor en modo partida.
func open_match(human_seats: int) -> void:
	ticket_key = Crypto.new().generate_random_bytes(NetTicket.KEY_SIZE)
	server.unix_time = func() -> int: return unix_now
	server.open_match(NetTicket.uuid_bytes(MATCH_UUID), ticket_key, human_seats)


func ticket(seat: int) -> PackedByteArray:
	return NetTicket.create(ticket_key, NetTicket.uuid_bytes(MATCH_UUID), seat,
			unix_now + NetTicket.LIFETIME_SECONDS)


static func certificate() -> String:
	if _certificate.is_empty():
		_certificate = identity()[0]
	return _certificate


## Certificado y clave nuevos en PEM, como los genera el GameHost.
static func identity() -> Array[String]:
	var crypto := Crypto.new()
	var key: CryptoKey = crypto.generate_rsa(2048)
	var certificate: X509Certificate = crypto.generate_self_signed_certificate(key,
			"CN=" + NetEnetTransport.TLS_NAME, "20200101000000", "20490101000000")
	# Godot incluye el NUL final al convertir el PEM a texto y lo informa.
	var printing: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var pem: Array[String] = [certificate.save_to_string(), key.save_to_string()]
	Engine.print_error_messages = printing
	return pem


## Cliente real que entra a la partida con el pase de ese asiento.
func enter(seat: int, archetype: int = 0, color: int = 0) -> Player:
	var player: Player = _new_player()
	player.client.connect_to_match("", 0, certificate(), ticket(seat), archetype, color)
	return player


## Eventos del servidor de un tipo, con sus datos.
func logged(event: String) -> Array[Dictionary]:
	return entries.filter(func(entry: Dictionary) -> bool: return entry["event"] == event)


func _new_player() -> Player:
	var player := Player.new()
	player.client.transport_factory = func() -> NetTransport:
		var endpoint: Endpoint = Endpoint.new()
		if player.cut:
			# Intento sin respuesta mientras dura el corte.
			endpoint.hub = hub
			endpoint.blocked = true
		else:
			endpoint = hub.open()
		player.endpoint = endpoint
		return endpoint
	player.client.input_provider = func(tick: int) -> VehicleInput:
		if player.predictor == null or not player.autopilot:
			return player.input
		player.predictor.advance_to(tick - 1)
		var vehicle: VehicleState = player.predictor.state.vehicles[player.client.my_id]
		var config: RaceConfig = player.predictor.config
		return PathFollower.drive(vehicle, config.tuning_for(vehicle.category),
				config.participants[vehicle.id].stats, fixture.track)
	player.client.race_started.connect(func(_info: Dictionary) -> void:
		if predict:
			player.predictor = NetPredictor.new(player.client, fixture.world, fixture.track))
	player.client.events_received.connect(func(events: Array[RaceEvent]) -> void:
		player.events.append_array(events)
		if player.predictor != null:
			player.predictor.add_server_events(events))
	player.client.result_received.connect(func(rows: Array[Dictionary]) -> void:
		player.rows = rows)
	player.client.closed.connect(func(reason: String) -> void: player.reason = reason)
	players.append(player)
	return player


func run(ticks: int) -> void:
	for index: int in ticks:
		hub.step()
		for player: Player in players:
			player.client.update(SimClock.TICK_DELTA)
			if player.predictor != null:
				player.predictor.update(SimClock.TICK_DELTA)
				player.shown.append_array(player.predictor.pop_events())
		server.poll()
		server.tick()


func set_cut(player: Player, value: bool) -> void:
	player.cut = value
	if player.endpoint != null:
		player.endpoint.blocked = value


## Entra con varios jugadores listos y avanza hasta que corre la carrera.
func start_race(count: int) -> void:
	for index: int in count:
		join(index % 4, index)
	run(3)
	server.min_players = count
	for player: Player in players:
		player.client.set_ready(true)
	run(40)


## Conexión cruda para enviar mensajes a mano.
func raw() -> Endpoint:
	var endpoint: Endpoint = hub.open()
	server.poll()
	endpoint.poll()
	return endpoint


func raw_send(endpoint: Endpoint, data: PackedByteArray,
		channel: int = NetProtocol.CHANNEL_CONTROL) -> void:
	endpoint.send(1, channel, data)
	server.poll()
	server.tick()


## Mensajes de un tipo recibidos por la conexión cruda.
static func received(endpoint: Endpoint, message: NetProtocol.Message) -> Array[PackedByteArray]:
	var result: Array[PackedByteArray] = []
	for event: Dictionary in endpoint.poll():
		if event["kind"] == NetTransport.Kind.PACKET \
				and NetMessages.type_of(event["data"]) == message:
			result.append(event["data"])
	return result
