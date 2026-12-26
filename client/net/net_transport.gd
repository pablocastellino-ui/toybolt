class_name NetTransport
extends RefCounted
## Envío y recepción de paquetes por par. La implementación real es NetEnetTransport;
## las pruebas usan una en memoria.

enum Kind { CONNECTED, DISCONNECTED, PACKET }


## Novedades: {kind, peer} y, en un paquete, {channel, data}.
func poll() -> Array[Dictionary]:
	return []


## La fiabilidad la define el canal.
func send(_peer: int, _channel: int, _data: PackedByteArray) -> void:
	pass


## Cierra tras entregar lo pendiente.
func disconnect_peer(_peer: int) -> void:
	pass


func flush() -> void:
	pass


func close() -> void:
	pass


func rtt_msec(_peer: int) -> float:
	return 0.0


## {sent_bytes, sent_packets, received_bytes, received_packets} desde la llamada
## anterior, sin las cabeceras de UDP e IP.
func pop_stats() -> Dictionary:
	return {"sent_bytes": 0, "sent_packets": 0, "received_bytes": 0, "received_packets": 0}
