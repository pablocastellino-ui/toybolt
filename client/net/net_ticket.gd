class_name NetTicket
extends RefCounted
## Pase de entrada a una partida (backend/SOCIAL.md):
## asiento u8 | vencimiento u32 LE (segundos Unix) | HMAC-SHA256.
## El mensaje firmado es la etiqueta, el UUID de la partida, el asiento y el vencimiento.

const SIZE: int = 37
const KEY_SIZE: int = 32
const MATCH_ID_SIZE: int = 16
## Asiento y vencimiento, al principio del pase.
const HEADER_SIZE: int = 5
const TAG: String = "toybolt-ticket-v1"
const LIFETIME_SECONDS: int = 120


## El cliente nunca arma pases: lo usan las pruebas y las herramientas.
static func create(key: PackedByteArray, match_id: PackedByteArray, seat: int,
		expires: int) -> PackedByteArray:
	var header := PackedByteArray()
	header.resize(HEADER_SIZE)
	header.encode_u8(0, seat)
	header.encode_u32(1, expires)
	return header + _signature(key, match_id, header)


## Asiento del pase, o -1 si no es de esta partida, venció o el asiento no existe.
static func verify(ticket: PackedByteArray, key: PackedByteArray, match_id: PackedByteArray,
		seats: int, unix_seconds: int) -> int:
	if ticket.size() != SIZE or key.size() != KEY_SIZE or match_id.size() != MATCH_ID_SIZE:
		return -1
	var header: PackedByteArray = ticket.slice(0, HEADER_SIZE)
	if not Crypto.new().constant_time_compare(_signature(key, match_id, header),
			ticket.slice(HEADER_SIZE)):
		return -1
	var seat: int = header.decode_u8(0)
	if unix_seconds >= header.decode_u32(1) or seat >= seats:
		return -1
	return seat


## Los 16 bytes del UUID en el orden en que se escribe; vacío si el texto no lo es.
static func uuid_bytes(text: String) -> PackedByteArray:
	var parts: PackedStringArray = text.split("-")
	var lengths: PackedInt32Array = [8, 4, 4, 4, 12]
	if parts.size() != lengths.size():
		return PackedByteArray()
	for index: int in parts.size():
		if parts[index].length() != lengths[index] or not _is_hex(parts[index]):
			return PackedByteArray()
	return "".join(parts).hex_decode()


## La clave escrita en 64 caracteres hexadecimales; vacía si el texto no lo es.
static func key_bytes(text: String) -> PackedByteArray:
	if text.length() != KEY_SIZE * 2 or not _is_hex(text):
		return PackedByteArray()
	return text.hex_decode()


static func _is_hex(text: String) -> bool:
	for index: int in text.length():
		if not "0123456789abcdefABCDEF".contains(text[index]):
			return false
	return true


static func _signature(key: PackedByteArray, match_id: PackedByteArray,
		header: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key,
			TAG.to_ascii_buffer() + match_id + header)
