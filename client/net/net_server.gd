class_name NetServer
extends RefCounted
## Sala y carrera autoritativas. poll() atiende la red y tick() avanza un paso
## (60 por segundo). Los plazos se cuentan en pasos propios, no con los de ENet.
##
## Modo partida (open_match): los asientos de los jugadores existen desde el arranque,
## se entra con pase firmado o secreto y corre una sola carrera. Los hechos que lee
## el GameHost salen por logged: player_gone y match_result.

## Registro sin datos personales ni secretos.
signal logged(event: String, data: Dictionary)

enum Phase { LOBBY, RACE, CLOSING, CLOSED }

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const RaceReport: GDScript = preload("res://server/race_report.gd")

const MAX_CLIENT_PACKET: int = 64
## Cubo de paquetes por par: ráfaga permitida y reposición por paso.
const BURST: float = 180.0
const REFILL: float = 2.0
const MAX_INVALID: int = 20
const MAX_EXCESS: int = 600
const HELLO_TIMEOUT: int = 300
## Espera máxima para vaciar las conexiones al cerrar.
const FLUSH_TICKS: int = 180


class Link:
	var seat: NetSeat = null
	var tokens: float = BURST
	var invalid: int = 0
	var excess: int = 0
	var connected_at: int = 0
	var closing: bool = false


var participants: int = RaceConfig.MAX_PARTICIPANTS
var min_players: int = 1
var laps: int = 3
var countdown_ticks: int = 180
var finish_countdown_ticks: int = 1800
var category: VehicleState.Category = VehicleState.Category.GROUND
var track_id: String = ""
## Termina al acabar una carrera.
var once: bool = false
## 0 usa una semilla aleatoria.
var race_seed: int = 0
## Pasos para empezar una partida sin que estén todos (30 s).
var start_wait_ticks: int = 1800
## Pasos para darla por abandonada si no hay nadie (60 s).
var empty_wait_ticks: int = 3600
## Hora en segundos Unix, para el vencimiento de los pases; las pruebas la reemplazan.
var unix_time: Callable = func() -> int: return int(Time.get_unix_time_from_system())

var phase: Phase = Phase.LOBBY
var simulation: RaceSimulation = null
var seats: Dictionary[int, NetSeat] = {}
## Paso propio del servidor.
var now: int = 0
var invalid_packets: int = 0
var dropped_packets: int = 0
var late_inputs: int = 0
var missed_inputs: int = 0

## Nodo de la pista: pone el terreno sorpresa de cada carrera. Sin él, no hay.
var builder: TrackBuilder
var terrain: bool = true

var _transport: NetTransport
var _world: SimWorld
var _track: TrackDefinition
var _links: Dictionary[int, Link] = {}
var _crypto: Crypto = Crypto.new()
var _race: int = 0
var _race_info: Dictionary = {}
var _report: RaceReport
var _result: PackedByteArray = PackedByteArray()
var _hazard_signature: Array = []
var _close_deadline: int = 0
var _match_id: PackedByteArray = PackedByteArray()
var _ticket_key: PackedByteArray = PackedByteArray()
## Asientos de jugador de la partida; 0 fuera del modo partida.
var _match_players: int = 0
## Asientos que ya no pueden volver: {status, finish_tick}.
var _gone: Dictionary[int, Dictionary] = {}
## Vacío mientras la partida no tiene resultado.
var _outcome: String = ""


func _init(transport: NetTransport, world: SimWorld, track: TrackDefinition) -> void:
	_transport = transport
	_world = world
	_track = track


## Pasa al modo partida. Llamar antes del primer paso, con participants ya asignado.
func open_match(match_id: PackedByteArray, ticket_key: PackedByteArray, players: int) -> void:
	assert(match_id.size() == NetTicket.MATCH_ID_SIZE and ticket_key.size() == NetTicket.KEY_SIZE
			and players >= 1 and players <= participants)
	_match_id = match_id
	_ticket_key = ticket_key
	_match_players = players
	once = true
	for id: int in players:
		var seat := NetSeat.new()
		seat.id = id
		seat.archetype = id % RaceSetup.ARCHETYPES.size()
		seat.color = id % NetProtocol.COLOR_COUNT
		seats[id] = seat


func peer_count() -> int:
	return _links.size()


func is_done() -> bool:
	return phase == Phase.CLOSED


func poll() -> void:
	if phase == Phase.CLOSED:
		return
	for event: Dictionary in _transport.poll():
		var peer: int = event["peer"]
		match event["kind"] as NetTransport.Kind:
			NetTransport.Kind.CONNECTED:
				var link := Link.new()
				link.connected_at = now
				_links[peer] = link
			NetTransport.Kind.DISCONNECTED:
				var gone: Link = _links.get(peer)
				if gone != null and gone.seat != null and gone.seat.peer == peer:
					gone.seat.peer = 0
				_links.erase(peer)
			NetTransport.Kind.PACKET:
				_receive(peer, event["channel"], event["data"])


func tick() -> void:
	if phase == Phase.CLOSED:
		return
	now += 1
	_check_links()
	_check_seats()
	if _match_players > 0 and _outcome.is_empty() and _gone.size() == _match_players:
		_abandon()
	match phase:
		Phase.LOBBY:
			if _can_start():
				_start_race()
			elif _match_players > 0 and now >= empty_wait_ticks and _connected_count() == 0:
				_abandon()
			elif now % 30 == 0:
				_send_lobby()
		Phase.RACE:
			_step_race()
		Phase.CLOSING:
			_check_closed()
	_transport.flush()


## Avisa a los jugadores y libera la red.
func close() -> void:
	if phase == Phase.CLOSED:
		return
	for peer: int in _links:
		if _links[peer].closing:
			continue
		_send(peer, NetMessages.goodbye(NetProtocol.Reason.SERVER_CLOSED))
		_transport.disconnect_peer(peer)
	_transport.flush()
	_transport.close()
	phase = Phase.CLOSED


func _receive(peer: int, channel: int, data: PackedByteArray) -> void:
	var link: Link = _links.get(peer)
	if link == null or link.closing:
		return
	if link.tokens < 1.0:
		dropped_packets += 1
		link.excess += 1
		if link.excess > MAX_EXCESS:
			_kick(peer, link)
		return
	link.tokens -= 1.0
	if data.size() > MAX_CLIENT_PACKET or not _dispatch(peer, link, channel, data):
		invalid_packets += 1
		link.invalid += 1
		if link.invalid >= MAX_INVALID:
			_kick(peer, link)


# Devuelve false si el paquete no es válido en este canal y estado.
func _dispatch(peer: int, link: Link, channel: int, data: PackedByteArray) -> bool:
	var message: int = NetMessages.type_of(data)
	var control: bool = channel == NetProtocol.CHANNEL_CONTROL
	var seat: NetSeat = link.seat
	if seat == null:
		return control and message == NetProtocol.Message.HELLO and _hello(peer, link, data)
	match message:
		NetProtocol.Message.INPUT:
			if channel != NetProtocol.CHANNEL_INPUT:
				return false
			var packet: Dictionary = NetInputCodec.decode(data)
			if packet.is_empty():
				return false
			_heard(seat)
			_accept_input(seat, packet)
		NetProtocol.Message.KEEPALIVE:
			if not control or not NetMessages.is_simple(data, NetProtocol.Message.KEEPALIVE):
				return false
			_heard(seat)
		NetProtocol.Message.READY:
			var request: Dictionary = NetMessages.decode_ready(data)
			if not control or request.is_empty():
				return false
			_heard(seat)
			# Con la carrera en curso puede llegar un aviso atrasado: se ignora.
			if phase == Phase.LOBBY and seat.ready != request["ready"]:
				seat.ready = request["ready"]
				_log("ready", {"id": seat.id, "ready": seat.ready})
				_send_lobby()
		NetProtocol.Message.LEAVE:
			if not control or not NetMessages.is_simple(data, NetProtocol.Message.LEAVE):
				return false
			_log("left", {"id": seat.id})
			_release(seat, "left")
			_drop(peer, link)
		_:
			return false
	return true


func _heard(seat: NetSeat) -> void:
	seat.last_packet = now
	seat.confirmed = true


func _hello(peer: int, link: Link, data: PackedByteArray) -> bool:
	var hello: Dictionary = NetMessages.decode_hello(data)
	if hello.is_empty():
		return false
	if hello["version"] != NetProtocol.VERSION:
		_reject(peer, link, NetProtocol.Reason.VERSION_MISMATCH)
		return true
	var secret: PackedByteArray = hello["secret"]
	if not secret.is_empty():
		for seat: NetSeat in seats.values():
			if _crypto.constant_time_compare(seat.secret, secret):
				_resume(peer, link, seat, true)
				return true
		_reject(peer, link, NetProtocol.Reason.SESSION_EXPIRED)
		return true
	var ticket: PackedByteArray = hello["ticket"]
	if _match_players > 0:
		_hello_ticket(peer, link, hello)
		return true
	if not ticket.is_empty():
		_reject(peer, link, NetProtocol.Reason.INVALID_TICKET)
		return true
	if phase != Phase.LOBBY:
		_reject(peer, link, NetProtocol.Reason.RACE_IN_PROGRESS)
		return true
	if seats.size() >= participants:
		_reject(peer, link, NetProtocol.Reason.SERVER_FULL)
		return true
	var seat := NetSeat.new()
	while seats.has(seat.id):
		seat.id += 1
	seat.secret = _crypto.generate_random_bytes(NetProtocol.SECRET_SIZE)
	seat.archetype = hello["archetype"]
	seat.color = _free_color(hello["color"], _used_colors())
	seat.peer = peer
	seat.last_packet = now
	seat.joined = true
	seats[seat.id] = seat
	link.seat = seat
	_log("player_joined", {"id": seat.id})
	_send_welcome(seat, false)
	_send_lobby()
	return true


# El pase manda sobre el asiento: quien entra último lo toma, con un secreto nuevo.
func _hello_ticket(peer: int, link: Link, hello: Dictionary) -> void:
	var id: int = NetTicket.verify(hello["ticket"], _ticket_key, _match_id, _match_players,
			unix_time.call() as int)
	if id < 0:
		_reject(peer, link, NetProtocol.Reason.INVALID_TICKET)
		return
	var seat: NetSeat = seats.get(id)
	if seat == null or _outcome == "abandoned":
		_reject(peer, link, NetProtocol.Reason.SESSION_EXPIRED)
		return
	var returning: bool = seat.joined
	seat.joined = true
	seat.confirmed = false
	seat.ready = false
	seat.secret = _crypto.generate_random_bytes(NetProtocol.SECRET_SIZE)
	if phase == Phase.LOBBY:
		seat.archetype = hello["archetype"]
		seat.color = _free_color(hello["color"], _used_colors(id))
	else:
		# Entra tarde: conserva lo que ya se anunció y le falta el resultado.
		seat.pending_result = true
	if not returning:
		_log("player_joined", {"id": id})
	_resume(peer, link, seat, returning)


func _resume(peer: int, link: Link, seat: NetSeat, returning: bool) -> void:
	if seat.peer != 0 and seat.peer != peer:
		var old: Link = _links.get(seat.peer)
		if old != null:
			old.seat = null
			_send(seat.peer, NetMessages.goodbye(NetProtocol.Reason.REPLACED))
			_drop(seat.peer, old)
	seat.peer = peer
	seat.last_packet = now
	seat.margin = -128
	link.seat = seat
	if returning:
		_log("reconnected", {"id": seat.id})
	_send_welcome(seat, returning)
	if phase == Phase.RACE:
		# El bot sigue al volante hasta que lleguen entradas a tiempo.
		_hand_to_bot(seat)
		seat.queue.clear()
		_send(peer, NetMessages.race_start(_race_info))
		_send(peer, NetEventCodec.encode_hazards(_race, simulation.state.hazards))
		_send(peer, NetStateCodec.encode(simulation.state, simulation.last_inputs, _race,
				seat.id, seat.margin))
		return
	if seat.pending_result:
		_deliver_result(seat)
	if phase == Phase.LOBBY:
		_send_lobby()


func _accept_input(seat: NetSeat, packet: Dictionary) -> void:
	# Entradas de una carrera anterior o ya terminada: no son un error.
	if phase != Phase.RACE or packet["race"] != _race:
		return
	var current: int = simulation.state.tick
	var newest: int = packet["tick"]
	var inputs: Array[VehicleInput] = packet["inputs"]
	var on_time: bool = false
	var late_before: int = seat.queue.late
	for index: int in inputs.size():
		if newest - index < 1:
			break
		if seat.queue.push(newest - index, inputs[index], current) \
				== NetInputQueue.Status.STORED:
			on_time = true
	late_inputs += seat.queue.late - late_before
	seat.margin = clampi(newest - current, -127, 127)
	if on_time and not seat.driving:
		seat.driving = true
		simulation.set_bot(seat.id, false)
		_log("control_recovered", {"id": seat.id, "tick": current})


func _hand_to_bot(seat: NetSeat) -> void:
	if phase != Phase.RACE or not seat.driving:
		return
	seat.driving = false
	simulation.set_bot(seat.id, true)
	_log("bot_takeover", {"id": seat.id, "tick": simulation.state.tick})


func _check_links() -> void:
	for peer: int in _links:
		var link: Link = _links[peer]
		link.tokens = minf(BURST, link.tokens + REFILL)
		if link.seat == null and not link.closing and now - link.connected_at > HELLO_TIMEOUT:
			_drop(peer, link)


func _check_seats() -> void:
	for seat: NetSeat in seats.values():
		# En la sala de una partida los asientos no vencen: se cuentan desde el inicio.
		var silence: int = now - seat.last_packet
		if silence < NetProtocol.SILENCE_TICKS:
			continue
		_hand_to_bot(seat)
		seat.ready = false
		if _match_players > 0 and phase == Phase.LOBBY:
			continue
		# Un intento de entrada abandonado no ocupa el lugar un minuto. En una partida
		# el asiento es del jugador: siempre se le reserva el plazo completo.
		var abandoned: bool = _match_players == 0 and not seat.confirmed
		if abandoned or silence >= NetProtocol.SILENCE_TICKS + NetProtocol.RESERVE_TICKS:
			_log("reservation_expired", {"id": seat.id})
			var link: Link = _links.get(seat.peer)
			if link != null:
				link.seat = null
				_drop(seat.peer, link)
			_release(seat, "disconnected")


# Libera el lugar; en carrera, el vehículo queda para un bot. En una partida sin
# terminar, el jugador no vuelve y se avisa una sola vez: el asiento deja de existir.
func _release(seat: NetSeat, status: String) -> void:
	_hand_to_bot(seat)
	if _match_players > 0 and _outcome.is_empty():
		_gone[seat.id] = {"status": status, "finish_tick": -1 if simulation == null
				else simulation.state.vehicles[seat.id].finish_tick}
		_log("player_gone", {"seat": seat.id, "status": status})
	seats.erase(seat.id)
	if phase == Phase.LOBBY:
		_send_lobby()


func _reject(peer: int, link: Link, reason: NetProtocol.Reason) -> void:
	_log("rejected", {"reason": NetProtocol.REASON_NAMES[reason]})
	_send(peer, NetMessages.reject(reason))
	_drop(peer, link)


func _kick(peer: int, link: Link) -> void:
	_log("kicked", {"id": -1 if link.seat == null else link.seat.id,
			"invalid": link.invalid, "excess": link.excess})
	_send(peer, NetMessages.goodbye(NetProtocol.Reason.KICKED))
	if link.seat != null:
		_release(link.seat, "left")
	_drop(peer, link)


func _drop(peer: int, link: Link) -> void:
	link.seat = null
	link.closing = true
	_transport.disconnect_peer(peer)


func _send(peer: int, data: PackedByteArray, channel: int = NetProtocol.CHANNEL_CONTROL) -> void:
	_transport.send(peer, channel, data)


func _broadcast(data: PackedByteArray) -> void:
	for seat: NetSeat in seats.values():
		if seat.peer != 0:
			_send(seat.peer, data)


func _send_welcome(seat: NetSeat, resumed: bool) -> void:
	_send(seat.peer, NetMessages.welcome(seat.id, seat.secret, category, participants,
			min_players, resumed, track_id))


func _send_lobby() -> void:
	var entries: Array[Dictionary] = []
	for seat: NetSeat in seats.values():
		entries.append({"id": seat.id, "archetype": seat.archetype, "color": seat.color,
				"ready": seat.ready, "connected": seat.is_connected_at(now)})
	_broadcast(NetMessages.lobby(entries))


# Colores de quienes ya entraron, sin contar el asiento indicado.
func _used_colors(except: int = -1) -> Array[int]:
	var used: Array[int] = []
	for seat: NetSeat in seats.values():
		if seat.joined and seat.id != except:
			used.append(seat.color)
	return used


static func _free_color(wanted: int, used: Array[int]) -> int:
	if not used.has(wanted):
		return wanted
	for color: int in NetProtocol.COLOR_COUNT:
		if not used.has(color):
			return color
	return wanted


func _connected_count() -> int:
	var count: int = 0
	for seat: NetSeat in seats.values():
		count += int(seat.is_connected_at(now))
	return count


func _can_start() -> bool:
	if _match_players > 0:
		var ready_count: int = 0
		for seat: NetSeat in seats.values():
			ready_count += int(seat.is_connected_at(now) and seat.ready)
		# Quien ya se fue no cuenta: su asiento dejó de existir.
		return (ready_count > 0 and ready_count == seats.size()) \
				or (now >= start_wait_ticks and _connected_count() > 0)
	var connected: int = 0
	for seat: NetSeat in seats.values():
		if not seat.is_connected_at(now):
			continue
		if not seat.ready:
			return false
		connected += 1
	return connected >= maxi(1, min_players)


func _start_race() -> void:
	_race = (_race + 1) & 0xFF
	var config: RaceConfig = RaceSetup.create(participants, category, true)
	config.race_seed = race_seed if race_seed != 0 \
			else _crypto.generate_random_bytes(7).hex_encode().hex_to_int()
	config.laps = laps
	config.terrain = terrain
	config.countdown_ticks = countdown_ticks
	config.finish_countdown_ticks = finish_countdown_ticks
	config.max_ticks = maxi(config.max_ticks, laps * 7200)
	var colors: Array[int] = _used_colors()
	var entries: Array[Dictionary] = []
	for id: int in participants:
		var seat: NetSeat = seats.get(id)
		var archetype: int = id % RaceSetup.ARCHETYPES.size()
		var color: int = 0
		if seat != null:
			if not seat.joined:
				# No llegó: arquetipo del bot de ese lugar y un color libre.
				seat.archetype = archetype
				seat.color = _free_color(id % NetProtocol.COLOR_COUNT, colors)
				colors.append(seat.color)
			archetype = seat.archetype
			color = seat.color
			config.participants[id].is_bot = false
			config.participants[id].stats = RaceSetup.archetype(
					RaceSetup.ARCHETYPES[archetype])
		else:
			color = _free_color(id % NetProtocol.COLOR_COUNT, colors)
			colors.append(color)
		entries.append({"archetype": archetype, "color": color, "player": seat != null})
	var pieces: Array[TerrainPiece] = []
	if builder != null:
		pieces = builder.place_terrain(config)
	_race_info = {"race": _race, "terrain": pieces,
			"track": track_id, "category": category, "laps": laps,
			"countdown_ticks": countdown_ticks, "max_ticks": config.max_ticks,
			"finish_countdown_ticks": finish_countdown_ticks, "participants": entries}
	simulation = RaceSimulation.new(config, _world, _track)
	_report = RaceReport.new()
	_hazard_signature = []
	phase = Phase.RACE
	for seat: NetSeat in seats.values():
		seat.ready = false
		seat.queue.clear()
		seat.margin = -128
		seat.pending_result = seat.joined
		seat.driving = true
		if not seat.joined:
			# Su plazo de reserva cuenta desde aquí.
			seat.last_packet = now
		if not seat.is_connected_at(now):
			_hand_to_bot(seat)
	_log("race_started", {"race": _race, "players": seats.size(),
			"participants": participants, "track": track_id})
	_broadcast(NetMessages.race_start(_race_info))
	_publish_events(simulation.start())


func _step_race() -> void:
	var state: RaceState = simulation.state
	var running: bool = state.phase == RaceState.Phase.RUNNING
	var inputs: Dictionary[int, VehicleInput] = {}
	for seat: NetSeat in seats.values():
		if not seat.driving:
			continue
		var missed_before: int = seat.queue.missed
		inputs[seat.id] = seat.queue.take(state.tick + 1, state.vehicles[seat.id].use_held)
		if running and not state.vehicles[seat.id].is_finished():
			missed_inputs += seat.queue.missed - missed_before
	_publish_events(simulation.step(inputs))
	var finished: bool = state.phase == RaceState.Phase.FINISHED
	_publish_hazards()
	if state.tick % NetProtocol.STATE_INTERVAL == 0 or finished:
		var shared: Dictionary = NetStateCodec.encode_shared(state, simulation.last_inputs)
		for seat: NetSeat in seats.values():
			if seat.peer != 0:
				_send(seat.peer, NetStateCodec.assemble(shared, state, _race, seat.id,
						seat.margin), NetProtocol.CHANNEL_STATE)
	if finished:
		_finish_race()


func _publish_events(events: Array[RaceEvent]) -> void:
	if events.is_empty():
		return
	_report.add(events)
	_broadcast(NetEventCodec.encode_events(_race, events))


func _publish_hazards() -> void:
	var signature: Array = []
	for patch: HazardPatch in simulation.state.hazards:
		signature.append_array([patch.get_instance_id(), patch.affected])
	if signature != _hazard_signature:
		_hazard_signature = signature
		_broadcast(NetEventCodec.encode_hazards(_race, simulation.state.hazards))


func _finish_race() -> void:
	var rows: Array[Dictionary] = []
	for vehicle: VehicleState in simulation.state.vehicles:
		rows.append({"id": vehicle.id, "position": vehicle.race_position,
				"finish_tick": vehicle.finish_tick,
				"laps": RaceProgress.laps_completed(vehicle, _track),
				"checkpoints": vehicle.checkpoints_passed,
				"bot": not seats.has(vehicle.id) or not seats[vehicle.id].driving})
	_result = NetMessages.result(_race, rows)
	_log("race_finished", {"race": _race, "tick": simulation.state.tick,
			"classification": _report.classification(simulation)})
	if _match_players > 0:
		_report_match("finished")
	phase = Phase.CLOSING if once else Phase.LOBBY
	_close_deadline = now + FLUSH_TICKS
	for seat: NetSeat in seats.values():
		seat.driving = false
		if seat.is_connected_at(now):
			_deliver_result(seat)
	simulation = null
	if phase == Phase.LOBBY:
		_send_lobby()


# Nadie llegó o se fueron todos: no hay clasificación que entregar.
func _abandon() -> void:
	_report_match("abandoned")
	for seat: NetSeat in seats.values():
		seat.driving = false
		seat.pending_result = false
	simulation = null
	phase = Phase.CLOSING
	_close_deadline = now + FLUSH_TICKS


# Un renglón por asiento de jugador, también los que ya no están.
func _report_match(outcome: String) -> void:
	_outcome = outcome
	var finished: bool = outcome == "finished"
	var rows: Array = []
	for id: int in _match_players:
		var vehicle: VehicleState = null if simulation == null else simulation.state.vehicles[id]
		var status: String = "disconnected"
		var finish_tick: int = -1 if vehicle == null else vehicle.finish_tick
		if _gone.has(id):
			status = _gone[id]["status"]
			# Lo que hizo después el bot no es del jugador.
			finish_tick = _gone[id]["finish_tick"]
		elif finished and seats[id].joined:
			status = "finished"
		else:
			finish_tick = -1
		rows.append({"seat": id, "position": vehicle.race_position if finished else 0,
				"finish_tick": finish_tick, "status": status})
	_log("match_result", {"outcome": outcome, "players": rows})


func _deliver_result(seat: NetSeat) -> void:
	seat.pending_result = false
	_send(seat.peer, _result)
	if once:
		_send(seat.peer, NetMessages.goodbye(NetProtocol.Reason.SERVER_CLOSED))
		var link: Link = _links.get(seat.peer)
		if link != null:
			_drop(seat.peer, link)
		_close_deadline = now + FLUSH_TICKS


# Con --once se espera a quien aún puede volver a buscar el resultado.
func _check_closed() -> void:
	for seat: NetSeat in seats.values():
		if seat.pending_result:
			return
	if _links.is_empty() or now >= _close_deadline:
		close()


func _log(event: String, data: Dictionary) -> void:
	logged.emit(event, data)
