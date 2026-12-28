extends RefCounted
## Validación de lo que llega del backend (backend/SOCIAL.md): tipos, rangos y tamaños.
## Lo que no cumple devuelve vacío y se ignora.

const ExternalText: GDScript = preload("res://platform/external_text.gd")
const ConnectScreen: GDScript = preload("res://ui/connect_screen.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const NAME_LENGTH: int = 24
const CHAT_LENGTH: int = 200
const MAX_MEMBERS: int = 8
const MAX_PARTICIPANTS: int = RaceConfig.MAX_PARTICIPANTS
const MAX_LIST: int = 200
const MAX_CERTIFICATE: int = 8192
## 37 bytes en base64.
const TICKET_LENGTH: int = 52
const PRIVACIES: Array[String] = ["invite", "friends", "code"]
const MODES: Array[String] = ["public", "private"]
const CATEGORIES: Array[String] = ["ground", "air", "space"]
static var TRACKS: Array[String] = TrackRegistry.ids()
const STATUSES: Array[String] = ["menu", "searching", "starting", "racing"]


## Identificadores: van en direcciones, así que solo letras, números y guiones.
static func id(value: Variant) -> String:
	if not value is String:
		return ""
	var text: String = value
	if text.is_empty() or text.length() > 64 \
			or RegEx.create_from_string("[^A-Za-z0-9-]").search(text) != null:
		return ""
	return text


## Entero dentro del rango, o `fallback`.
static func integer(value: Variant, lowest: int, highest: int, fallback: int = -1) -> int:
	if not (value is int or value is float) or not is_finite(value) or value != floor(value) \
			or value < lowest or value > highest:
		return fallback
	return int(value)


static func name(value: Variant) -> String:
	var text: String = ExternalText.clean(value, NAME_LENGTH).strip_edges()
	return text if not text.is_empty() else "Jugador"


static func group(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var data: Dictionary = value
	var result: Dictionary = {
		"id": id(data.get("id")),
		"revision": integer(data.get("revision"), 0, 1 << 52),
		"leaderId": id(data.get("leaderId")),
		"code": "",
		"privacy": _one(data.get("privacy"), PRIVACIES),
		"mode": _one(data.get("mode"), MODES),
		"category": _one(data.get("category"), CATEGORIES),
		"track": _one(data.get("track"), TRACKS),
		"laps": integer(data.get("laps"), 1, 10),
		"participants": integer(data.get("participants"), 2, MAX_PARTICIPANTS),
		"status": _one(data.get("status"), STATUSES),
		"searchSeconds": integer(data.get("searchSeconds"), 0, 86400, 0),
	}
	if data.get("code") is String:
		var code: String = data["code"]
		if code.length() == 6 and RegEx.create_from_string("[^A-Z0-9]").search(code) == null:
			result["code"] = code
	for key: String in ["id", "leaderId", "privacy", "mode", "category", "track", "status"]:
		if (result[key] as String).is_empty():
			return {}
	if result["revision"] < 0 or result["laps"] < 0 or result["participants"] < 0:
		return {}
	var list: Variant = data.get("members")
	if not list is Array or (list as Array).is_empty() or (list as Array).size() > MAX_MEMBERS:
		return {}
	var members: Array[Dictionary] = []
	for item: Variant in list:
		if not item is Dictionary or id(item.get("playerId")).is_empty():
			return {}
		members.append({
			"playerId": id(item.get("playerId")),
			"displayName": name(item.get("displayName")),
			"ready": item.get("ready") == true,
			"online": item.get("online") == true,
			"racing": item.get("racing") == true,
		})
	result["members"] = members
	return result


static func invites(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in _objects(value):
		var invite_id: String = id(item.get("id"))
		if invite_id.is_empty():
			continue
		result.append({
			"id": invite_id,
			"name": name(item.get("fromDisplayName")),
			"expires": _unix_time(item.get("expiresAt")),
		})
	return result


## Lista de personas (amigos, solicitudes o bloqueados).
static func people(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in _objects(value):
		var player: String = id(item.get("playerId"))
		if player.is_empty():
			continue
		result.append({
			"playerId": player,
			"displayName": name(item.get("displayName")),
			"online": item.get("online") == true,
			"groupId": id(item.get("groupId")),
		})
	return result


static func chat(data: Dictionary) -> Dictionary:
	var player: String = id(data.get("playerId"))
	var text: String = ExternalText.clean(data.get("text"), CHAT_LENGTH).strip_edges()
	if player.is_empty() or text.is_empty():
		return {}
	return {"playerId": player, "name": name(data.get("displayName")), "text": text}


static func race(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var data: Dictionary = value
	var result: Dictionary = {
		"id": id(data.get("id")),
		"mode": _one(data.get("mode"), MODES),
		"category": _one(data.get("category"), CATEGORIES),
		"track": _one(data.get("track"), TRACKS),
		"laps": integer(data.get("laps"), 1, 10),
		"participants": integer(data.get("participants"), 2, MAX_PARTICIPANTS),
		"port": integer(data.get("port"), 1, 65535),
		"seat": integer(data.get("seat"), 0, MAX_PARTICIPANTS - 1),
	}
	for key: String in ["id", "mode", "category", "track"]:
		if (result[key] as String).is_empty():
			return {}
	for key: String in ["laps", "participants", "port", "seat"]:
		if result[key] < 0:
			return {}
	var host: Variant = data.get("host")
	var certificate: Variant = data.get("certificate")
	if not host is String or not ConnectScreen.is_valid_host(host) or not certificate is String \
			or (certificate as String).length() > MAX_CERTIFICATE \
			or not (certificate as String).begins_with("-----BEGIN CERTIFICATE-----"):
		return {}
	var pass_bytes: PackedByteArray = ticket(data.get("ticket"))
	if pass_bytes.is_empty():
		return {}
	result["host"] = host
	result["certificate"] = certificate
	result["ticket"] = pass_bytes
	var players: Array[Dictionary] = []
	for item: Dictionary in _objects(data.get("players")):
		var seat: int = integer(item.get("seat"), 0, MAX_PARTICIPANTS - 1)
		var player: String = id(item.get("playerId"))
		if seat >= 0 and not player.is_empty() and players.size() < MAX_PARTICIPANTS:
			players.append({"seat": seat, "playerId": player,
					"displayName": name(item.get("displayName"))})
	result["players"] = players
	return result


## Los 37 bytes del pase, o vacío.
static func ticket(value: Variant) -> PackedByteArray:
	if not value is String or (value as String).length() != TICKET_LENGTH \
			or RegEx.create_from_string("^[A-Za-z0-9+/]+==$").search(value) == null:
		return PackedByteArray()
	var bytes: PackedByteArray = Marshalls.base64_to_raw(value)
	return bytes if bytes.size() == NetTicket.SIZE else PackedByteArray()


static func _one(value: Variant, allowed: Array[String]) -> String:
	return value if value is String and allowed.has(value) else ""


static func _objects(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for item: Variant in (value as Array).slice(0, MAX_LIST):
			if item is Dictionary:
				result.append(item)
	return result


# ISO 8601 en UTC; se ignoran las fracciones. 0 si no se entiende.
static func _unix_time(value: Variant) -> int:
	if not value is String or RegEx.create_from_string(
			"^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d").search(value) == null:
		return 0
	return Time.get_unix_time_from_datetime_string((value as String).left(19))
