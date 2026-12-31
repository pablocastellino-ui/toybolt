class_name NetClient
extends RefCounted
## Conexión de un jugador, sin interfaz. Llamar a update() en cada fotograma:
## atiende la red, produce una entrada por paso y reintenta si se corta.

signal lobby_changed(players: Array[Dictionary])
## Una vez por carrera; al reconectar solo cambia el estado.
signal race_started(info: Dictionary)
signal state_received(tick: int)
signal events_received(events: Array[RaceEvent])
signal result_received(rows: Array[Dictionary])
## Falso al perder la conexión; verdadero al recuperarla.
signal connection_changed(online: bool)
signal closed(reason: String)

enum Status { IDLE, CONNECTING, LOBBY, RACING, CLOSED }

const HISTORY: int = 120
const SILENCE_SECONDS: float = 3.0
const ATTEMPT_SECONDS: float = 1.5
## Con DTLS hay más idas y vueltas antes de conectar, y sus reenvíos tardan 1 s.
const SECURE_ATTEMPT_SECONDS: float = 3.0
const RETRY_SECONDS: float = 60.0
const KEEPALIVE_SECONDS: float = 0.5
## Adelanto buscado de las entradas respecto del paso del servidor.
const TARGET_MARGIN: int = 4
## Desfase en pasos a partir del cual el reloj salta en lugar de corregirse.
const JUMP_TICKS: int = 15
const MAX_STEPS_PER_UPDATE: int = 10

## Devuelve la VehicleInput del paso que recibe como argumento.
var input_provider: Callable
## Crea un transporte que intenta conectarse; las pruebas lo reemplazan.
var transport_factory: Callable

var status: Status = Status.IDLE
var online: bool = false
var my_id: int = -1
var players: Array[Dictionary] = []
var race_info: Dictionary = {}
## Datos del servidor, desde la bienvenida.
var track_id: String = ""
var category: VehicleState.Category = VehicleState.Category.GROUND
var participants: int = 0
var min_players: int = 1
## Estado de la carrera según lo recibido. No tiene semilla ni bots.
var state: RaceState = RaceState.new()
## Entrada actual de cada vehículo, para extrapolar a los rivales.
var vehicle_inputs: Array[VehicleInput] = []
## Bloque completo del vehículo propio y el paso al que corresponde.
var own_state: VehicleState = null
var own_state_tick: int = -1
var server_tick: int = 0
## Paso de la última entrada producida; va por delante del servidor.
var local_tick: int = 0
var margin: int = -128
var rtt_msec: float = 0.0

var states_received: int = 0
var states_lost: int = 0
var reconnections: int = 0
var invalid_packets: int = 0
var clock_jumps: int = 0
var sent_bytes: int = 0
var sent_packets: int = 0
var received_bytes: int = 0
var received_packets: int = 0

var _transport: NetTransport = null
var _server_peer: int = 0
var _secret: PackedByteArray = PackedByteArray()
## Pase de la partida; vacío al entrar por dirección y puerto.
var _ticket: PackedByteArray = PackedByteArray()
var _attempt_seconds: float = ATTEMPT_SECONDS
var _category: int = 0
var _archetype: int = 0
var _color: int = 0
var _ready_wanted: bool = false
var _time: float = 0.0
var _last_received: float = 0.0
var _attempt_started: float = 0.0
var _lost_at: float = 0.0
var _last_keepalive: float = 0.0
var _accumulator: float = 0.0
var _rate: float = 1.0
## Llegó un estado y falta ajustar el reloj.
var _unsynchronized: bool = false
var _margin_average: float = TARGET_MARGIN
var _jump_wait: int = 0
var _race: int = -1
var _categories: PackedInt32Array = PackedInt32Array()
var _history: Array[VehicleInput] = []
var _history_ticks: PackedInt64Array = PackedInt64Array()


func _init() -> void:
	_history.resize(HISTORY)
	_history_ticks.resize(HISTORY)
	_history_ticks.fill(-1)


func connect_to(host: String, port: int, category: VehicleState.Category,
		archetype: int, color: int) -> void:
	if not transport_factory.is_valid():
		transport_factory = func() -> NetTransport:
			var transport := NetEnetTransport.new()
			transport.connect_to(host, port)
			return transport
	_category = category
	_start(archetype, color)


## Entra a una partida del backend: DTLS con ese certificado (PEM) y el pase. Tras la
## bienvenida se reconecta con el secreto. Conectar las señales antes: con datos
## inválidos cierra enseguida con "invalid_ticket".
func connect_to_match(host: String, port: int, certificate: String, ticket: PackedByteArray,
		archetype: int, color: int) -> void:
	var parsed: X509Certificate = NetEnetTransport.parse_certificate(certificate)
	if parsed == null or ticket.size() != NetTicket.SIZE:
		_close(NetProtocol.REASON_NAMES[NetProtocol.Reason.INVALID_TICKET])
		return
	if not transport_factory.is_valid():
		transport_factory = func() -> NetTransport:
			var transport := NetEnetTransport.new()
			transport.connect_to(host, port, parsed)
			return transport
	_ticket = ticket.duplicate()
	_attempt_seconds = SECURE_ATTEMPT_SECONDS
	_start(archetype, color)


## Renueva el pase, que vence a los 2 minutos; se usa si aún no hubo bienvenida.
func set_ticket(ticket: PackedByteArray) -> void:
	if ticket.size() == NetTicket.SIZE:
		_ticket = ticket.duplicate()


func _start(archetype: int, color: int) -> void:
	_archetype = archetype
	_color = color
	status = Status.CONNECTING
	_lost_at = _time
	_open()


func set_ready(value: bool) -> void:
	_ready_wanted = value
	if online and status == Status.LOBBY:
		_send(NetMessages.ready(value))


## Salida voluntaria: el servidor libera el lugar enseguida.
func leave() -> void:
	if status == Status.CLOSED:
		return
	if online:
		_send(NetMessages.simple(NetProtocol.Message.LEAVE))
		_transport.disconnect_peer(_server_peer)
		_transport.flush()
	_close("left")


## Fracción del paso siguiente ya transcurrida, para interpolar.
func step_fraction() -> float:
	return clampf(_accumulator, 0.0, 1.0)


## Segundos que quedan para recuperar la conexión antes de abandonar.
func retry_seconds_left() -> float:
	return maxf(0.0, RETRY_SECONDS - (_time - _lost_at))


## Entrada propia guardada de ese paso (ya cuantizada), o null.
func input_at(tick: int) -> VehicleInput:
	var slot: int = posmod(tick, HISTORY)
	return _history[slot] if _history_ticks[slot] == tick else null


func update(delta: float) -> void:
	if status == Status.IDLE or status == Status.CLOSED:
		return
	_time += delta
	_receive()
	if _unsynchronized:
		_unsynchronized = false
		_synchronize()
	if status == Status.CLOSED:
		return
	if online:
		if _time - _last_received > SILENCE_SECONDS:
			_lose_connection()
			return
		rtt_msec = _transport.rtt_msec(_server_peer)
		if status == Status.LOBBY and _time - _last_keepalive >= KEEPALIVE_SECONDS:
			_last_keepalive = _time
			_send(NetMessages.simple(NetProtocol.Message.KEEPALIVE))
		if status == Status.RACING:
			_advance(delta)
	elif _time - _lost_at > RETRY_SECONDS:
		_close("timeout")
		return
	elif _time - _attempt_started > _attempt_seconds:
		_open()
	if _transport != null:
		_transport.flush()
		_collect_stats()


func _open() -> void:
	_drop_transport()
	_attempt_started = _time
	_transport = transport_factory.call() as NetTransport


func _drop_transport() -> void:
	if _transport == null:
		return
	_collect_stats()
	_transport.close()
	_transport = null


func _collect_stats() -> void:
	var stats: Dictionary = _transport.pop_stats()
	sent_bytes += int(stats["sent_bytes"])
	sent_packets += int(stats["sent_packets"])
	received_bytes += int(stats["received_bytes"])
	received_packets += int(stats["received_packets"])


func _lose_connection() -> void:
	# Hasta el nuevo aviso de inicio no se leen estados: podrían adelantarse a él.
	_categories = PackedInt32Array()
	online = false
	_lost_at = _time
	connection_changed.emit(false)
	_open()


func _close(reason: String) -> void:
	_drop_transport()
	online = false
	status = Status.CLOSED
	closed.emit(reason)


func _send(data: PackedByteArray, channel: int = NetProtocol.CHANNEL_CONTROL) -> void:
	_transport.send(_server_peer, channel, data)


func _receive() -> void:
	if _transport == null:
		return
	for event: Dictionary in _transport.poll():
		if status == Status.CLOSED:
			return
		match event["kind"] as NetTransport.Kind:
			NetTransport.Kind.CONNECTED:
				_server_peer = event["peer"]
				var credential: PackedByteArray = _ticket if _secret.is_empty() else _secret
				_send(NetMessages.hello(credential, _category, _archetype, _color))
			NetTransport.Kind.DISCONNECTED:
				if online:
					_lose_connection()
					return
			NetTransport.Kind.PACKET:
				_last_received = _time
				if not _handle(event["data"]):
					invalid_packets += 1


func _handle(data: PackedByteArray) -> bool:
	var message: int = NetMessages.type_of(data)
	match message:
		NetProtocol.Message.WELCOME:
			return _on_welcome(NetMessages.decode_welcome(data))
		NetProtocol.Message.REJECT, NetProtocol.Message.GOODBYE:
			var notice: Dictionary = NetMessages.decode_reason(data)
			if notice.is_empty():
				return false
			_close(NetProtocol.REASON_NAMES[notice["reason"]])
		NetProtocol.Message.LOBBY:
			var lobby: Dictionary = NetMessages.decode_lobby(data)
			if lobby.is_empty():
				return false
			status = Status.LOBBY
			if players != lobby["players"]:
				players = lobby["players"]
				lobby_changed.emit(players)
		NetProtocol.Message.RACE_START:
			return _on_race_start(NetMessages.decode_race_start(data))
		NetProtocol.Message.STATE:
			return _on_state(data)
		NetProtocol.Message.EVENTS:
			var packet: Dictionary = NetEventCodec.decode_events(data)
			if packet.is_empty():
				return false
			if packet["race"] == _race:
				events_received.emit(packet["events"])
		NetProtocol.Message.HAZARDS:
			var hazards: Dictionary = NetEventCodec.decode_hazards(data)
			if hazards.is_empty():
				return false
			if hazards["race"] == _race:
				state.hazards = hazards["hazards"]
		NetProtocol.Message.RESULT:
			var result: Dictionary = NetMessages.decode_result(data)
			if result.is_empty():
				return false
			status = Status.LOBBY
			_ready_wanted = false
			state.phase = RaceState.Phase.FINISHED
			result_received.emit(result["rows"])
		_:
			return false
	return true


func _on_welcome(welcome: Dictionary) -> bool:
	if welcome.is_empty():
		return false
	my_id = welcome["id"]
	track_id = welcome["track"]
	category = welcome["category"]
	participants = welcome["participants"]
	min_players = welcome["min_players"]
	_secret = welcome["secret"]
	online = true
	if welcome["resumed"]:
		reconnections += 1
	if not welcome["resumed"] or status == Status.CONNECTING:
		status = Status.LOBBY
	_last_keepalive = -KEEPALIVE_SECONDS
	if _ready_wanted and status == Status.LOBBY:
		_send(NetMessages.ready(true))
	connection_changed.emit(true)
	return true


func _on_race_start(info: Dictionary) -> bool:
	if info.is_empty():
		return false
	# Al reconectar a la misma carrera no se vuelve a avisar el inicio.
	var fresh: bool = status != Status.RACING or info["race"] != _race
	race_info = info
	_race = info["race"]
	status = Status.RACING
	_ready_wanted = false
	state = RaceState.new()
	state.phase = RaceState.Phase.COUNTDOWN
	_categories = PackedInt32Array()
	vehicle_inputs = []
	for id: int in info["participants"].size():
		var vehicle := VehicleState.new()
		vehicle.id = id
		vehicle.category = info["category"]
		state.vehicles.append(vehicle)
		vehicle_inputs.append(VehicleInput.new())
		_categories.append(info["category"])
	own_state = null
	own_state_tick = -1
	server_tick = 0
	local_tick = 0
	margin = -128
	_rate = 1.0
	_accumulator = 0.0
	_history_ticks.fill(-1)
	_unsynchronized = false
	if fresh:
		race_started.emit(info)
	return true


func _on_state(data: PackedByteArray) -> bool:
	# Puede adelantarse al aviso de inicio, que viaja por otro canal.
	if _categories.is_empty():
		return true
	var packet: Dictionary = NetStateCodec.decode(data, _categories)
	if packet.is_empty():
		return false
	var tick: int = packet["tick"]
	if packet["race"] != _race or tick <= own_state_tick or status != Status.RACING:
		return true
	states_received += 1
	if own_state_tick >= 0:
		states_lost += maxi(0, (tick - own_state_tick) / NetProtocol.STATE_INTERVAL - 1)
	server_tick = tick
	own_state_tick = tick
	state.tick = tick
	state.phase = packet["phase"]
	state.finish_deadline = packet["finish_deadline"]
	state.capsule_ticks = packet["capsule_ticks"]
	state.vehicles = packet["vehicles"]
	state.missiles = packet["missiles"]
	state.movables = packet["movables"]
	vehicle_inputs = packet["inputs"]
	if my_id < state.vehicles.size():
		own_state = state.vehicles[my_id].duplicate_state()
	margin = packet["margin"]
	_unsynchronized = true
	state_received.emit(tick)
	return true


# Adelanta o atrasa el reloj propio para que las entradas lleguen con margen.
func _synchronize() -> void:
	var rtt_ticks: int = ceili(rtt_msec * SimClock.TICK_RATE / 1000.0)
	if local_tick == 0:
		local_tick = server_tick + rtt_ticks + TARGET_MARGIN
		_margin_average = TARGET_MARGIN
		_jump_wait = rtt_ticks + 30
		return
	_jump_wait = maxi(0, _jump_wait - NetProtocol.STATE_INTERVAL)
	if margin == -128:
		return
	var error: int = TARGET_MARGIN - margin
	if absi(error) > JUMP_TICKS:
		# El margen informado tarda un viaje en reflejar el salto anterior.
		if _jump_wait == 0:
			local_tick = maxi(1, local_tick + error)
			clock_jumps += 1
			_history_ticks.fill(-1)
			_margin_average = TARGET_MARGIN
			_jump_wait = rtt_ticks + 30
			_rate = 1.0
		return
	_margin_average = lerpf(_margin_average, margin, 0.1)
	var drift: float = TARGET_MARGIN - _margin_average
	_rate = 1.0 if absf(drift) < 1.0 else 1.0 + clampf(drift * 0.01, -0.05, 0.05)


func _advance(delta: float) -> void:
	if local_tick == 0 or state.phase == RaceState.Phase.FINISHED:
		return
	_accumulator += delta * SimClock.TICK_RATE * _rate
	var steps: int = 0
	while _accumulator >= 1.0 and steps < MAX_STEPS_PER_UPDATE:
		_accumulator -= 1.0
		steps += 1
		local_tick += 1
		var input: VehicleInput = null
		if input_provider.is_valid():
			input = input_provider.call(local_tick) as VehicleInput
		if input == null:
			input = VehicleInput.new()
		var slot: int = local_tick % HISTORY
		_history[slot] = NetInputCodec.quantize(input)
		_history_ticks[slot] = local_tick
		if local_tick % NetProtocol.INPUT_INTERVAL == 0:
			_send_inputs()
	# Tras un fotograma muy largo no se producen las entradas atrasadas: solo avanza el reloj.
	if _accumulator >= 1.0:
		local_tick += int(_accumulator)
		_accumulator = fposmod(_accumulator, 1.0)


func _send_inputs() -> void:
	var inputs: Array[VehicleInput] = []
	for back: int in NetProtocol.INPUT_REDUNDANCY:
		var input: VehicleInput = input_at(local_tick - back)
		if input == null:
			break
		inputs.append(input)
	_send(NetInputCodec.encode(_race, local_tick, inputs), NetProtocol.CHANNEL_INPUT)
