class_name NetEnetTransport
extends NetTransport
## ENetConnection directo, sin la API de multijugador de Godot.

const MAX_EVENTS_PER_POLL: int = 2000
## Nombre del certificado de cada carrera; el mismo que usa el GameHost.
const TLS_NAME: String = "toybolt-race"

var _host: ENetConnection
var _secure: bool = false
var _peers: Dictionary[int, ENetPacketPeer] = {}


## Devuelve falso si no puede abrir el puerto o configurar el cifrado.
## Con tls (TLSOptions.server) todo va por DTLS.
func listen(address: String, port: int, max_peers: int, tls: TLSOptions = null) -> bool:
	_secure = tls != null
	_host = ENetConnection.new()
	if _host.create_host_bound(address, port, max_peers, NetProtocol.CHANNELS) != OK:
		_host = null
		return false
	if tls != null and _host.dtls_server_setup(tls) != OK:
		return _abort()
	_compress()
	return true


## Inicia la conexión; llega CONNECTED cuando el servidor responde. Con certificado
## todo va por DTLS y solo se acepta al servidor que tenga su clave privada.
## Devuelve falso si no puede: nunca se conecta sin cifrar lo que se pidió cifrado.
func connect_to(address: String, port: int, certificate: X509Certificate = null) -> bool:
	_secure = certificate != null
	_host = ENetConnection.new()
	if _host.create_host(1, NetProtocol.CHANNELS) != OK:
		_host = null
		return false
	if certificate != null and _host.dtls_client_setup(TLS_NAME,
			TLSOptions.client(certificate, TLS_NAME)) != OK:
		return _abort()
	_compress()
	if _host.connect_to_host(address, port, NetProtocol.CHANNELS) == null:
		return _abort()
	return true


## null si el texto no es un certificado PEM. No registra el error del motor.
static func parse_certificate(pem: String) -> X509Certificate:
	if not pem.contains("-----BEGIN CERTIFICATE-----"):
		return null
	var certificate := X509Certificate.new()
	var printing: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var error: Error = certificate.load_from_string(pem)
	Engine.print_error_messages = printing
	return certificate if error == OK else null


## null si el certificado o la clave privada (PEM) no son válidos. No registra nada de ellos.
static func server_tls(certificate_pem: String, key_pem: String) -> TLSOptions:
	var certificate: X509Certificate = parse_certificate(certificate_pem)
	if certificate == null or not key_pem.contains("PRIVATE KEY-----"):
		return null
	var key := CryptoKey.new()
	var printing: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var error: Error = key.load_from_string(key_pem)
	Engine.print_error_messages = printing
	return TLSOptions.server(key, certificate) if error == OK else null


func _abort() -> bool:
	_host.destroy()
	_host = null
	return false


# Con compresión la bajada de 8 aviones queda bajo los 80 kbit/s. Ambos extremos igual.
func _compress() -> void:
	_host.compress(ENetConnection.COMPRESS_RANGE_CODER)


func poll() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if _host == null:
		return events
	for index: int in MAX_EVENTS_PER_POLL:
		var event: Array = _service()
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


# Con DTLS, el motor informa como error cada datagrama que no completa el saludo: uno
# atrasado de una sesión ya cerrada o cualquiera que envíe un extraño. No son fallos
# propios y no deben llenar el registro.
func _service() -> Array:
	var printing: bool = Engine.print_error_messages
	if _secure:
		Engine.print_error_messages = false
	var event: Array = _host.service(0)
	Engine.print_error_messages = printing
	return event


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
