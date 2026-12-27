extends RefCounted
## Backend y WebSocket simulados para las pruebas de grupos y partidas.

const Realtime: GDScript = preload("res://platform/realtime.gd")

const ME: String = "11111111-1111-1111-1111-111111111111"
const OTHER: String = "22222222-2222-2222-2222-222222222222"
const GROUP_ID: String = "33333333-3333-3333-3333-333333333333"
const MATCH_ID: String = "44444444-4444-4444-4444-444444444444"


class Http:
	extends "res://platform/http_json.gd"
	## "METHOD /ruta" -> [código, datos]. Lo que no está responde 204.
	var replies: Dictionary = {}
	## Cada pedido: {"key", "headers", "body"}.
	var requests: Array[Dictionary] = []

	func last(key: String) -> Dictionary:
		for index: int in range(requests.size() - 1, -1, -1):
			if requests[index]["key"] == key:
				return requests[index]
		return {}

	func count(key: String) -> int:
		return requests.filter(func(request: Dictionary) -> bool:
			return request["key"] == key).size()

	func send(method: HTTPClient.Method, url: String,
			headers: PackedStringArray = PackedStringArray(), body: Variant = null) -> Response:
		await (Engine.get_main_loop() as SceneTree).process_frame
		var names: Dictionary = {HTTPClient.METHOD_GET: "GET", HTTPClient.METHOD_POST: "POST",
				HTTPClient.METHOD_PUT: "PUT", HTTPClient.METHOD_DELETE: "DELETE"}
		var key: String = "%s %s" % [names[method],
				url.trim_prefix("http://127.0.0.1:5080/v1")]
		requests.append({"key": key, "headers": headers, "body": body})
		var response := Response.new()
		if key.begins_with("POST /auth/"):
			response.status = 200
			response.data = {"accessToken": "acceso", "refreshToken": "r", "profile": {
					"playerId": ME, "displayName": "Ana", "friendCode": "ABCDEFGH"}}
			return response
		var reply: Array = replies.get(key, [204, null])
		response.status = reply[0]
		response.data = reply[1]
		return response


class Link:
	extends "res://platform/realtime.gd".Link
	var current: WebSocketPeer.State = WebSocketPeer.STATE_CONNECTING
	var code: int = -1
	var inbox: PackedStringArray = PackedStringArray()
	var url: String = ""
	var headers: PackedStringArray = PackedStringArray()

	func open(address: String, sent: PackedStringArray) -> Error:
		url = address
		headers = sent
		return OK

	func poll() -> void:
		pass

	func state() -> WebSocketPeer.State:
		return current

	func take() -> PackedStringArray:
		var result: PackedStringArray = inbox
		inbox = PackedStringArray()
		return result

	func close_code() -> int:
		return code

	func close() -> void:
		current = WebSocketPeer.STATE_CLOSED


static func member(id: String, name: String, ready: bool = false) -> Dictionary:
	return {"playerId": id, "displayName": name, "ready": ready, "online": true,
			"racing": false, "joinedAt": "2026-12-27T10:00:00Z"}


static func group(revision: int, members: Array = []) -> Dictionary:
	return {"id": GROUP_ID, "revision": revision, "leaderId": ME, "code": "ABC234",
			"privacy": "code", "mode": "private", "category": "ground", "track": "test_track",
			"laps": 1, "participants": 2, "status": "menu", "searchSeconds": 0,
			"members": members if not members.is_empty() else [member(ME, "Ana")]}


static func race(mode: String = "private", ticket: PackedByteArray = PackedByteArray(),
		certificate: String = "-----BEGIN CERTIFICATE-----\nx\n") -> Dictionary:
	var bytes: PackedByteArray = ticket
	if bytes.is_empty():
		bytes.resize(NetTicket.SIZE)
	return {"id": MATCH_ID, "mode": mode, "category": "ground", "track": "test_track",
			"laps": 1, "participants": 2, "host": "127.0.0.1", "port": 7777,
			"certificate": certificate, "ticket": Marshalls.raw_to_base64(bytes), "seat": 0,
			"players": [{"seat": 0, "playerId": ME, "displayName": "Ana"},
					{"seat": 1, "playerId": OTHER, "displayName": "Beto"}]}
