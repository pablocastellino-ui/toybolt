class_name NetProtocol
extends RefCounted
## Constantes del protocolo de carrera. Cambiar el formato de un mensaje exige subir VERSION.

const VERSION: int = 21
const MAGIC: int = 0x59424F54
const SECRET_SIZE: int = 16
## Campo fijo de HELLO; lo que no usa la credencial va en cero.
const CREDENTIAL_SIZE: int = NetTicket.SIZE
const COLOR_COUNT: int = 16
const DEFAULT_PORT: int = 24565

const CHANNEL_INPUT: int = 0 ## No confiable, sin orden.
const CHANNEL_STATE: int = 1 ## No confiable; se descartan los atrasados.
const CHANNEL_CONTROL: int = 2 ## Confiable y ordenado.
const CHANNELS: int = 3

## Un estado cada dos pasos: 30 Hz.
const STATE_INTERVAL: int = 2
const INPUT_INTERVAL: int = 2
## Entradas que lleva cada paquete.
const INPUT_REDUNDANCY: int = 4
## Pasos sin paquetes para dar por perdida una conexión (3 s).
const SILENCE_TICKS: int = 180
## Pasos que se reserva el lugar tras la desconexión (60 s).
const RESERVE_TICKS: int = 3600

enum Message {
	# Del cliente al servidor.
	HELLO = 1,
	KEEPALIVE = 2,
	READY = 3,
	LEAVE = 4,
	INPUT = 5,
	# Del servidor al cliente.
	WELCOME = 16,
	REJECT = 17,
	LOBBY = 18,
	RACE_START = 19,
	STATE = 20,
	EVENTS = 21,
	HAZARDS = 22,
	RESULT = 23,
	GOODBYE = 24,
}

## Qué credencial lleva HELLO.
enum Credential { NONE = 0, SECRET = 1, TICKET = 2 }

## Motivo de un rechazo o cierre.
enum Reason {
	VERSION_MISMATCH = 1,
	SERVER_FULL = 2,
	RACE_IN_PROGRESS = 3,
	SESSION_EXPIRED = 4,
	KICKED = 5,
	SERVER_CLOSED = 6,
	REPLACED = 7,
	INVALID_TICKET = 8,
}

const REASON_NAMES: Dictionary[int, String] = {
	Reason.VERSION_MISMATCH: "version_mismatch",
	Reason.SERVER_FULL: "server_full",
	Reason.RACE_IN_PROGRESS: "race_in_progress",
	Reason.SESSION_EXPIRED: "session_expired",
	Reason.KICKED: "kicked",
	Reason.SERVER_CLOSED: "server_closed",
	Reason.REPLACED: "replaced",
	Reason.INVALID_TICKET: "invalid_ticket",
}
