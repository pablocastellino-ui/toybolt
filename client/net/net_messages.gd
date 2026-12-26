class_name NetMessages
extends RefCounted
## Mensajes de sala y control. Cada decode devuelve un diccionario vacío si el
## mensaje no tiene el tipo, la longitud o los rangos esperados.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const MAX_LAPS: int = 20


static func type_of(data: PackedByteArray) -> int:
	return -1 if data.is_empty() else data[0]


## secret vacío al entrar por primera vez.
static func hello(secret: PackedByteArray, category: int, archetype: int, color: int,
		version: int = NetProtocol.VERSION) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.HELLO)
	writer.u32(NetProtocol.MAGIC)
	writer.u16(version)
	var known: bool = secret.size() == NetProtocol.SECRET_SIZE
	writer.u8(1 if known else 0)
	var blank := PackedByteArray()
	blank.resize(NetProtocol.SECRET_SIZE)
	writer.bytes(secret if known else blank)
	writer.u8(category)
	writer.u8(archetype)
	writer.u8(color)
	return writer.data()


## Con otra versión solo se interpreta el encabezado: {version}.
static func decode_hello(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.HELLO)
	var magic: int = reader.u32()
	var version: int = reader.u16()
	if reader.failed or magic != NetProtocol.MAGIC:
		return {}
	if version != NetProtocol.VERSION:
		return {"version": version}
	var known: bool = reader.ranged(reader.u8(), 0, 1) == 1
	var secret: PackedByteArray = reader.bytes(NetProtocol.SECRET_SIZE)
	var result: Dictionary = {
		"version": version,
		"secret": secret if known else PackedByteArray(),
		"category": reader.ranged(reader.u8(), 0, 1),
		"archetype": reader.ranged(reader.u8(), 0, RaceSetup.ARCHETYPES.size() - 1),
		"color": reader.ranged(reader.u8(), 0, NetProtocol.COLOR_COUNT - 1),
	}
	return result if reader.finished() else {}


static func simple(message: NetProtocol.Message) -> PackedByteArray:
	return PackedByteArray([message])


static func is_simple(data: PackedByteArray, message: NetProtocol.Message) -> bool:
	return data.size() == 1 and data[0] == message


static func ready(value: bool) -> PackedByteArray:
	return PackedByteArray([NetProtocol.Message.READY, 1 if value else 0])


static func decode_ready(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.READY)
	var value: int = reader.ranged(reader.u8(), 0, 1)
	return {"ready": value == 1} if reader.finished() else {}


static func welcome(id: int, secret: PackedByteArray, category: int, participants: int,
		min_players: int, resumed: bool, track: String) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.WELCOME)
	writer.u8(id)
	writer.bytes(secret)
	writer.u8(category)
	writer.u8(participants)
	writer.u8(min_players)
	writer.u8(1 if resumed else 0)
	_write_track(writer, track)
	return writer.data()


static func decode_welcome(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.WELCOME)
	var result: Dictionary = {
		"id": reader.ranged(reader.u8(), 0, RaceConfig.MAX_PARTICIPANTS - 1),
		"secret": reader.bytes(NetProtocol.SECRET_SIZE),
		"category": reader.ranged(reader.u8(), 0, 1),
		"participants": reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS),
		"min_players": reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS),
		"resumed": reader.ranged(reader.u8(), 0, 1) == 1,
		"track": _read_track(reader),
	}
	return result if reader.finished() and not String(result["track"]).is_empty() else {}


static func reject(reason: NetProtocol.Reason) -> PackedByteArray:
	return _reason(NetProtocol.Message.REJECT, reason)


static func goodbye(reason: NetProtocol.Reason) -> PackedByteArray:
	return _reason(NetProtocol.Message.GOODBYE, reason)


## Sirve para REJECT y GOODBYE: {reason, version}.
static func decode_reason(data: PackedByteArray) -> Dictionary:
	var reader := NetReader.new(data)
	var message: int = reader.u8()
	if message != NetProtocol.Message.REJECT and message != NetProtocol.Message.GOODBYE:
		return {}
	var result: Dictionary = {
		"reason": reader.ranged(reader.u8(), 1, NetProtocol.Reason.REPLACED),
		"version": reader.u16(),
	}
	return result if reader.finished() else {}


## entries: {id, archetype, color, ready, connected}.
static func lobby(entries: Array[Dictionary]) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.LOBBY)
	writer.u8(entries.size())
	for entry: Dictionary in entries:
		writer.u8(entry["id"])
		writer.u8(entry["archetype"])
		writer.u8(entry["color"])
		writer.u8(int(entry["ready"]))
		writer.u8(int(entry["connected"]))
	return writer.data()


static func decode_lobby(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.LOBBY)
	var count: int = reader.ranged(reader.u8(), 0, RaceConfig.MAX_PARTICIPANTS)
	var entries: Array[Dictionary] = []
	for index: int in count:
		entries.append({
			"id": reader.ranged(reader.u8(), 0, RaceConfig.MAX_PARTICIPANTS - 1),
			"archetype": reader.ranged(reader.u8(), 0, RaceSetup.ARCHETYPES.size() - 1),
			"color": reader.ranged(reader.u8(), 0, NetProtocol.COLOR_COUNT - 1),
			"ready": reader.ranged(reader.u8(), 0, 1) == 1,
			"connected": reader.ranged(reader.u8(), 0, 1) == 1,
		})
	return {"players": entries} if reader.finished() else {}


## info: {race, track, category, laps, countdown_ticks, max_ticks,
## finish_countdown_ticks, participants: [{archetype, color, player}]}.
static func race_start(info: Dictionary) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.RACE_START)
	writer.u8(info["race"])
	_write_track(writer, info["track"])
	writer.u8(info["category"])
	writer.u8(info["laps"])
	writer.u16(info["countdown_ticks"])
	writer.u32(info["max_ticks"])
	writer.u16(info["finish_countdown_ticks"])
	var participants: Array = info["participants"]
	writer.u8(participants.size())
	for participant: Dictionary in participants:
		writer.u8(participant["archetype"])
		writer.u8(participant["color"])
		writer.u8(int(participant["player"]))
	return writer.data()


static func decode_race_start(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.RACE_START)
	var result: Dictionary = {"race": reader.u8()}
	var track: String = _read_track(reader)
	if track.is_empty():
		return {}
	result["track"] = track
	result["category"] = reader.ranged(reader.u8(), 0, 1)
	result["laps"] = reader.ranged(reader.u8(), 1, MAX_LAPS)
	result["countdown_ticks"] = reader.u16()
	result["max_ticks"] = reader.ranged(reader.u32(), 1, 0x7FFFFFFF)
	result["finish_countdown_ticks"] = reader.u16()
	var count: int = reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS)
	var participants: Array[Dictionary] = []
	for index: int in count:
		participants.append({
			"archetype": reader.ranged(reader.u8(), 0, RaceSetup.ARCHETYPES.size() - 1),
			"color": reader.ranged(reader.u8(), 0, NetProtocol.COLOR_COUNT - 1),
			"player": reader.ranged(reader.u8(), 0, 1) == 1,
		})
	result["participants"] = participants
	return result if reader.finished() else {}


## rows: {id, position, finish_tick, laps, checkpoints, bot}.
static func result(race: int, rows: Array[Dictionary]) -> PackedByteArray:
	var writer := NetWriter.new(NetProtocol.Message.RESULT)
	writer.u8(race)
	writer.u8(rows.size())
	for row: Dictionary in rows:
		writer.u8(row["id"])
		writer.u8(row["position"])
		writer.i32(row["finish_tick"])
		writer.u8(row["laps"])
		writer.u16(row["checkpoints"])
		writer.u8(int(row["bot"]))
	return writer.data()


static func decode_result(data: PackedByteArray) -> Dictionary:
	var reader := _open(data, NetProtocol.Message.RESULT)
	var race: int = reader.u8()
	var count: int = reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS)
	var rows: Array[Dictionary] = []
	for index: int in count:
		rows.append({
			"id": reader.ranged(reader.u8(), 0, RaceConfig.MAX_PARTICIPANTS - 1),
			"position": reader.ranged(reader.u8(), 1, RaceConfig.MAX_PARTICIPANTS),
			"finish_tick": reader.ranged(reader.i32(), -1, 0x7FFFFFFF),
			"laps": reader.u8(),
			"checkpoints": reader.u16(),
			"bot": reader.ranged(reader.u8(), 0, 1) == 1,
		})
	return {"race": race, "rows": rows} if reader.finished() else {}


static func _write_track(writer: NetWriter, track: String) -> void:
	var bytes: PackedByteArray = track.to_ascii_buffer()
	writer.u8(bytes.size())
	writer.bytes(bytes)


# Solo una pista conocida: se compara sin convertir bytes arbitrarios a texto.
static func _read_track(reader: NetReader) -> String:
	var name: PackedByteArray = reader.bytes(reader.ranged(reader.u8(), 1, 32))
	for id: String in TrackRegistry.SCENES:
		if id.to_ascii_buffer() == name:
			return id
	return ""


static func _reason(message: NetProtocol.Message,
		reason: NetProtocol.Reason) -> PackedByteArray:
	var writer := NetWriter.new(message)
	writer.u8(reason)
	writer.u16(NetProtocol.VERSION)
	return writer.data()


static func _open(data: PackedByteArray, message: NetProtocol.Message) -> NetReader:
	var reader := NetReader.new(data)
	reader.ranged(reader.u8(), message, message)
	return reader
