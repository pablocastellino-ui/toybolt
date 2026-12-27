class_name NetSeat
extends RefCounted
## Lugar de un jugador en el servidor. Sobrevive a sus conexiones.

var id: int = 0
## Secreto para volver a entrar. No se registra.
var secret: PackedByteArray = PackedByteArray()
## Par conectado; 0 si no hay.
var peer: int = 0
var archetype: int = 0
var color: int = 0
var ready: bool = false
## Paso del servidor del último paquete válido.
var last_packet: int = 0
## Falso mientras un bot conduce su vehículo.
var driving: bool = false
## Envió algo después de entrar: ya tiene el secreto. Si no, el lugar no se reserva.
var confirmed: bool = false
## Falta entregarle el resultado de la última carrera.
var pending_result: bool = false
## Falso en un asiento de partida que todavía no ocupó nadie.
var joined: bool = false
var queue: NetInputQueue = NetInputQueue.new()
## Adelanto en pasos de su última entrada; -128 si no hay dato.
var margin: int = -128


func is_connected_at(now: int) -> bool:
	return peer != 0 and now - last_packet < NetProtocol.SILENCE_TICKS
