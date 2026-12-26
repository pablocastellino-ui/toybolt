class_name NetEnetTransport
extends NetTransport
## ENetConnection directo, sin la API de multijugador de Godot.

const MAX_EVENTS_PER_POLL: int = 2000

var _host: ENetConnection
var _peers: Dictionary[int, ENetPacketPeer] = {}


## Devuelve falso si no puede abrir el puerto.
func listen(address: String, port: int, max_peers: int) -> bool:
	_host = ENetConnection.new()
	if _host.create_host_bound(address, port, max_peers, NetProtocol.CHANNELS) != OK:
		return false
	_compress()
	return true


## Inicia la conexión; llega CONNECTED cuando el servidor responde.
func connect_to(address: String, port: int) -> void:
	_host = ENetConnection.new()
	if _host.create_host(1, NetProtocol.CHANNELS) == OK:
		_compress()
		_host.connect_to_host(address, port, NetProtocol.CHANNELS)


# Con compresión la bajada de 8 aviones queda bajo los 80 kbit/s. Ambos extremos igual.
func _compress() -> void:
	_host.compress(ENetConnection.COMPRESS_RANGE_CODER)


func poll() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if _host == null:
		return events
	for index: int in MAX_EVENTS_PER_POLL:
		var event: Array = _host.service(0)
		var type: ENetConnection.EventType = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = event[1]
		var id: int = peer.get_instance_id()
		match type:
			ENetConnection.EVENT_CONNECT:
				_peers[id] = peer
				# ENet descarta envíos no confiables si sube la latencia: aquí no conviene.
				peer.throttle_configure(5000, 32, 0)
				events.append({"kind": Kind.CONNECTED, "peer": id})
			ENetConnection.EVENT_DISCONNECT:
				_peers.erase(id)
				events.append({"kind": Kind.DISCONNECTED, "peer": id})
			ENetConnection.EVENT_RECEIVE:
				events.append({"kind": Kind.PACKET, "peer": id, "channel": event[3],
						"data": peer.get_packet()})
	return events


func send(peer: int, channel: int, data: PackedByteArray) -> void:
	var target: ENetPacketPeer = _peers.get(peer)
	# Un par que se está cerrando, o ajeno al juego, puede no tener el canal.
	if target == null or not target.is_active() or channel >= target.get_channels():
		return
	var flags: int = 0
	if channel == NetProtocol.CHANNEL_CONTROL:
		flags = ENetPacketPeer.FLAG_RELIABLE
	elif channel == NetProtocol.CHANNEL_INPUT:
		flags = ENetPacketPeer.FLAG_UNSEQUENCED
	target.send(channel, data, flags)


func disconnect_peer(peer: int) -> void:
	var target: ENetPacketPeer = _peers.get(peer)
	if target != null and target.is_active():
		target.peer_disconnect_later()


func flush() -> void:
	if _host != null:
		_host.flush()


func close() -> void:
	if _host == null:
		return
	for peer: ENetPacketPeer in _peers.values():
		if peer.is_active():
			peer.peer_disconnect_now()
	_peers.clear()
	_host.destroy()
	_host = null


func rtt_msec(peer: int) -> float:
	var target: ENetPacketPeer = _peers.get(peer)
	if target == null or not target.is_active():
		return 0.0
	return target.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)


func pop_stats() -> Dictionary:
	if _host == null:
		return super()
	return {
		"sent_bytes": int(_host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
		"sent_packets": int(_host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)),
		"received_bytes": int(_host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)),
		"received_packets":
				int(_host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)),
	}
