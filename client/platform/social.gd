extends Node
## Grupos, invitaciones, amigos, chat, búsqueda y partida (backend/SOCIAL.md). Las acciones
## van por HTTP; los avisos llegan por el WebSocket. Las pantallas escuchan las señales.

signal group_changed
signal invites_changed
signal friends_changed
signal chat_changed
## Cambió el aviso al jugador, la conexión o la espera.
signal status_changed
## Hay una carrera a la que conectarse.
signal match_received(match_info: Dictionary)
signal match_finished(match_id: String)

const HttpJson: GDScript = preload("res://platform/http_json.gd")
const Realtime: GDScript = preload("res://platform/realtime.gd")
const SocialData: GDScript = preload("res://platform/social_data.gd")
const InviteLink: GDScript = preload("res://platform/invite_link.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")

const SETTINGS_PATH: String = "user://social.json"
const SETTINGS_VERSION: int = 1
const CHAT_LIMIT: int = 100
const MUTED_LIMIT: int = 200

## El script de la cuenta; sin tipo para no depender en círculo.
var account: Node = null
var realtime: Realtime = null
## Conecta el WebSocket cuando la cuenta está en línea; las pruebas lo dejan apagado.
var auto_connect: bool = false
var settings_path: String = SETTINGS_PATH

## Vacío sin grupo.
var group: Dictionary = {}
var game_invites: Array[Dictionary] = []
var friends: Array[Dictionary] = []
var incoming: Array[Dictionary] = []
var outgoing: Array[Dictionary] = []
var blocked: Array[Dictionary] = []
var chat: Array[Dictionary] = []
var chat_enabled: bool = true
## Jugadores silenciados en este equipo.
var muted: Dictionary = {}
var match_info: Dictionary = {}
## Último resultado avisado por el backend.
var last_result: Dictionary = {}
var message: String = ""
var message_is_error: bool = false
var busy: bool = false

## Revisión mínima aceptada de cada grupo.
var _floor: Dictionary = {}
## Carreras terminadas o abandonadas: no se vuelve a entrar.
var _finished: Dictionary = {}
var _search_base: int = 0
var _cooldown_until: int = 0
var _friends_wanted: bool = false
var _prune_wait: float = 1.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	realtime = Realtime.new()
	realtime.message_received.connect(handle_message)
	realtime.status_changed.connect(func() -> void: status_changed.emit())


func setup(owner_account: Node, api_url: String, http: HttpJson) -> void:
	account = owner_account
	realtime.api_url = api_url
	realtime.headers = func() -> PackedStringArray:
		return PackedStringArray(["Authorization: Bearer " + account.backend.access_token(),
				_protocol_header()])
	realtime.session_check = func() -> bool:
		var response: HttpJson.Response = await account.backend.get_profile()
		return response.ok()
	add_child(realtime)
	account.changed.connect(_on_account_changed)
	account.invites_changed.connect(func() -> void: invites_changed.emit())
	# Al salir del juego, los pedidos pendientes terminan sin avisar a las pantallas.
	http.closing.connect(set_block_signals.bind(true))


func _ready() -> void:
	_load_settings()


func _process(delta: float) -> void:
	_prune_wait -= delta
	if _prune_wait > 0.0:
		return
	_prune_wait = 1.0
	var now: float = Time.get_unix_time_from_system()
	var count: int = game_invites.size()
	game_invites = game_invites.filter(func(invite: Dictionary) -> bool:
		return invite["expires"] == 0 or invite["expires"] > now)
	if count != game_invites.size():
		invites_changed.emit()


func my_id() -> String:
	if account == null or account.backend == null:
		return ""
	return SocialData.id(account.backend.profile.get("playerId"))


func friend_code() -> String:
	if account == null or account.backend == null:
		return ""
	return SocialData.id(account.backend.profile.get("friendCode"))


func in_group() -> bool:
	return not group.is_empty()


func is_leader() -> bool:
	return in_group() and group["leaderId"] == my_id()


## El integrante con ese id, o vacío.
func member(player_id: String) -> Dictionary:
	for item: Dictionary in group.get("members", []):
		if item["playerId"] == player_id:
			return item
	return {}


func searching() -> bool:
	return group.get("status") == "searching"


func search_seconds() -> int:
	return maxi(0, (Time.get_ticks_msec() - _search_base) / 1000) if searching() else 0


## Segundos de espera por abandonos; 0 si no hay.
func cooldown_seconds() -> int:
	return maxi(0, ceili((_cooldown_until - Time.get_ticks_msec()) / 1000.0))


## Invitaciones del juego y de la tienda: {source, id, name}.
func pending_invites() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for invite: Dictionary in game_invites:
		result.append({"source": "game", "id": invite["id"], "name": invite["name"]})
	if account != null:
		for invite: PlatformService.Invite in account.invites:
			result.append({"source": "store", "id": invite.id,
					"name": SocialData.name(invite.from_name)})
	return result


# --- Avisos del WebSocket ---

func handle_message(data: Dictionary) -> void:
	match data.get("type"):
		"state":
			_apply_group(data.get("group"), "")
			_apply_invites(data.get("invites"))
			_apply_match(data.get("match"))
			if _friends_wanted:
				load_friends()
		"group":
			_apply_group(data.get("group"), str(data.get("reason", "")))
		"invites":
			_apply_invites(data.get("invites"))
		"friends":
			if _friends_wanted:
				load_friends()
		"chat":
			_apply_chat(data)
		"search":
			if data.get("status") == "cancelled":
				_say(describe_cancel(str(data.get("reason", ""))), true)
		"match":
			_apply_match(data.get("match"))
		"result":
			_apply_result(data)


# null significa que no hay grupo; uno mal formado se ignora.
func _apply_group(value: Variant, reason: String) -> void:
	if value == null:
		_clear_group()
		if reason == "kicked":
			_say("Te expulsaron del grupo.", true)
		elif reason == "closed":
			_say("El grupo se cerró.", true)
		return
	var next: Dictionary = SocialData.group(value)
	if next.is_empty() or next["revision"] < _floor.get(next["id"], 0):
		return
	if group.get("id") != next["id"]:
		chat.clear()
		chat_changed.emit()
	_floor[next["id"]] = next["revision"]
	group = next
	_search_base = Time.get_ticks_msec() - int(next["searchSeconds"]) * 1000
	group_changed.emit()


func _clear_group() -> void:
	if group.is_empty():
		return
	# Salir cambia la revisión: una respuesta atrasada no debe devolver el grupo.
	_floor[group["id"]] = int(group["revision"]) + 1
	group = {}
	chat.clear()
	chat_changed.emit()
	group_changed.emit()


func _apply_invites(value: Variant) -> void:
	if not value is Array:
		return
	game_invites = SocialData.invites(value)
	invites_changed.emit()


func _apply_chat(data: Dictionary) -> void:
	var entry: Dictionary = SocialData.chat(data)
	if entry.is_empty() or not chat_enabled or muted.has(entry["playerId"]) or not in_group():
		return
	chat.append(entry)
	if chat.size() > CHAT_LIMIT:
		chat = chat.slice(chat.size() - CHAT_LIMIT)
	chat_changed.emit()


func _apply_match(value: Variant) -> void:
	var next: Dictionary = SocialData.race(value)
	if next.is_empty() or _finished.has(next["id"]):
		return
	next["received_msec"] = Time.get_ticks_msec()
	match_info = next
	match_received.emit(next)


func _apply_result(data: Dictionary) -> void:
	var id: String = SocialData.id(data.get("matchId"))
	if id.is_empty():
		return
	var outcome: String = str(data.get("outcome", ""))
	last_result = {"matchId": id, "outcome": outcome}
	if outcome == "failed":
		_say("La carrera falló y no cuenta.", true)
	finish_match(id)


## La carrera terminó o el jugador la dejó.
func finish_match(id: String) -> void:
	var known: bool = _finished.has(id)
	_finished[id] = true
	if match_info.get("id") == id:
		match_info = {}
	if not known:
		match_finished.emit(id)


# --- Grupo ---

func refresh_group() -> void:
	var before: Dictionary = group
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_GET, "/groups/current")
	if not response.ok():
		return
	var value: Variant = response.object().get("group")
	# Un "sin grupo" que viajaba mientras se creaba uno no lo borra.
	if value != null or is_same(before, group):
		_apply_group(value, "")


func create_group() -> bool:
	return await _enter_group("/groups", null)


## body: {"code"}, {"inviteId"}, {"inviteToken"} o {"groupId"}.
func join(body: Dictionary) -> bool:
	return await _enter_group("/groups/join", body)


func join_code(code: String) -> bool:
	var clean: String = code.strip_edges().to_upper()
	if clean.length() != 6 or RegEx.create_from_string("[^A-Z0-9]").search(clean) != null:
		_say(describe("invalid_code"), true)
		return false
	return await join({"code": clean})


func leave_group() -> bool:
	if not await _act(HTTPClient.METHOD_POST, "/groups/leave"):
		return false
	_clear_group()
	return true


func set_ready(value: bool) -> bool:
	return await _change(HTTPClient.METHOD_PUT, "/groups/ready", {"ready": value})


## Solo los campos que cambian.
func update_settings(changes: Dictionary) -> bool:
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_PUT, "/groups/settings",
			changes)
	if not response.ok():
		_fail(response)
		# La pantalla vuelve a mostrar lo vigente.
		group_changed.emit()
		return false
	_apply_group(response.data, "")
	return true


func make_leader(player_id: String) -> bool:
	return await _change(HTTPClient.METHOD_POST, "/groups/leader", {"playerId": player_id})


func kick(player_id: String) -> bool:
	return await _change(HTTPClient.METHOD_POST, "/groups/kick", {"playerId": player_id})


func start_search() -> bool:
	_say("", false)
	return await _change(HTTPClient.METHOD_POST, "/groups/start")


func cancel_search() -> bool:
	return await _change(HTTPClient.METHOD_POST, "/groups/cancel")


func send_chat(text: String) -> bool:
	var clean: String = text.strip_edges().left(SocialData.CHAT_LENGTH)
	if clean.is_empty():
		return false
	return await _act(HTTPClient.METHOD_POST, "/groups/messages", {"text": clean})


func invite_player(player_id: String) -> bool:
	return await _act(HTTPClient.METHOD_POST, "/groups/invites", {"playerId": player_id},
			"Invitación enviada.")


## Invita por la tienda con un token de un solo uso.
func invite_store_friend(friend_id: String) -> bool:
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_POST,
			"/groups/invite-tokens")
	var token: Variant = response.object().get("token")
	if not response.ok() or not token is String \
			or InviteLink.parse(InviteLink.build(token)).is_empty():
		_fail(response)
		return false
	var sent: bool = await account.send_invite(friend_id, InviteLink.build(token))
	_say("Invitación enviada." if sent else "No se pudo enviar la invitación.", not sent)
	return sent


## Si ya está en un grupo, sale: la pantalla lo confirma antes.
func accept_invite(entry: Dictionary) -> bool:
	if in_group() and not await leave_group():
		return false
	if entry["source"] == "game":
		var joined: bool = await join({"inviteId": entry["id"]})
		game_invites = game_invites.filter(func(invite: Dictionary) -> bool:
			return invite["id"] != entry["id"])
		invites_changed.emit()
		return joined
	var token: String = account.accept_invite(entry["id"])
	if token.is_empty():
		_say(describe("invite_expired"), true)
		return false
	return await join({"inviteToken": token})


func reject_invite(entry: Dictionary) -> void:
	if entry["source"] == "store":
		account.reject_invite(entry["id"])
		return
	game_invites = game_invites.filter(func(invite: Dictionary) -> bool:
		return invite["id"] != entry["id"])
	invites_changed.emit()
	await _act(HTTPClient.METHOD_DELETE, "/groups/invites/" + str(entry["id"]).uri_encode())


# --- Partida ---

## Pase nuevo; vacío si la carrera ya no admite al jugador.
func renew_ticket(match_id: String) -> PackedByteArray:
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_POST,
			"/matches/%s/ticket" % match_id.uri_encode())
	if not response.ok():
		_fail(response)
		return PackedByteArray()
	return SocialData.ticket(response.object().get("ticket"))


## Vuelve a la carrera en curso, si no se salió de ella.
func rejoin_match() -> void:
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_GET, "/matches/current")
	if not response.ok():
		_fail(response)
		return
	var value: Variant = response.object().get("match")
	if value == null:
		_say(describe("match_not_found"), true)
		return
	_finished.erase(SocialData.race(value).get("id", ""))
	_apply_match(value)


# --- Amigos y moderación ---

func load_friends() -> void:
	_friends_wanted = true
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_GET, "/friends")
	if not response.ok():
		_fail(response)
		return
	friends = SocialData.people(response.object().get("friends"))
	incoming = SocialData.people(response.object().get("incoming"))
	outgoing = SocialData.people(response.object().get("outgoing"))
	friends_changed.emit()


func load_blocks() -> void:
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_GET, "/blocks")
	if not response.ok():
		_fail(response)
		return
	blocked = SocialData.people(response.object().get("players"))
	friends_changed.emit()


func add_friend_code(code: String) -> bool:
	var clean: String = SocialData.id(code.strip_edges().to_upper())
	if clean.length() != 8:
		_say("El código de amigo tiene 8 caracteres.", true)
		return false
	return await _friend_act(HTTPClient.METHOD_POST, "/friends/requests",
			{"friendCode": clean}, "Solicitud enviada.")


func add_friend(player_id: String) -> bool:
	return await _friend_act(HTTPClient.METHOD_POST, "/friends/requests",
			{"playerId": player_id}, "Solicitud enviada.")


func accept_friend(player_id: String) -> bool:
	return await _friend_act(HTTPClient.METHOD_POST,
			"/friends/%s/accept" % player_id.uri_encode(), null, "Ahora son amigos.")


## Elimina la amistad, rechaza o cancela la solicitud.
func remove_friend(player_id: String) -> bool:
	return await _friend_act(HTTPClient.METHOD_DELETE,
			"/friends/" + player_id.uri_encode(), null, "")


func block(player_id: String) -> bool:
	var done: bool = await _friend_act(HTTPClient.METHOD_PUT,
			"/blocks/" + player_id.uri_encode(), null, "Jugador bloqueado.")
	if done:
		chat = chat.filter(func(entry: Dictionary) -> bool: return entry["playerId"] != player_id)
		chat_changed.emit()
		load_blocks()
	return done


func unblock(player_id: String) -> bool:
	var done: bool = await _friend_act(HTTPClient.METHOD_DELETE,
			"/blocks/" + player_id.uri_encode(), null, "Jugador desbloqueado.")
	if done:
		load_blocks()
	return done


func report(player_id: String, reason: String, match_id: String = "") -> bool:
	var body: Dictionary = {"playerId": player_id, "reason": reason}
	if not match_id.is_empty():
		body["matchId"] = match_id
	return await _act(HTTPClient.METHOD_POST, "/reports", body, "Denuncia enviada.")


func set_muted(player_id: String, value: bool) -> void:
	if value and muted.size() < MUTED_LIMIT:
		muted[player_id] = true
		chat = chat.filter(func(entry: Dictionary) -> bool: return entry["playerId"] != player_id)
	elif not value:
		muted.erase(player_id)
	_save_settings()
	chat_changed.emit()
	group_changed.emit()


func set_chat_enabled(value: bool) -> void:
	chat_enabled = value
	if not value:
		chat.clear()
	_save_settings()
	chat_changed.emit()


# --- Mensajes ---

static func describe(code: String) -> String:
	match code:
		"network":
			return "El servidor no responde."
		"blocked_url":
			return "La dirección del servidor no está permitida: usa https."
		"invalid_request":
			return "El pedido no es válido."
		"player_not_found":
			return "No se encontró a ese jugador."
		"already_friends":
			return "Ya son amigos."
		"request_not_found":
			return "Esa solicitud ya no está."
		"already_in_group":
			return "Ya estás en un grupo."
		"not_in_group":
			return "No estás en un grupo."
		"not_leader":
			return "Solo el líder puede hacer eso."
		"member_not_found":
			return "Ese jugador ya no está en el grupo."
		"group_busy":
			return "El grupo está buscando o en carrera."
		"invalid_code":
			return "Ese código no existe. Revísalo y escribe otro."
		"invite_expired":
			return "La invitación venció. Pide otra o entra con un código."
		"group_full":
			return "El grupo está lleno: no hay lugar."
		"version_mismatch":
			return "Las versiones del juego no coinciden. Actualiza antes de unirte."
		"group_private":
			return "El grupo es privado: hace falta una invitación."
		"rate_limited":
			return "Demasiados intentos. Espera un momento."
		"not_ready":
			return "Todos los integrantes deben estar listos."
		"group_too_large":
			return "La partida pública admite hasta 4 integrantes. Usa una privada."
		"cooldown":
			return "Hay una espera por abandonar carreras."
		"no_capacity":
			return "No hay servidores de carrera libres. Intenta en un momento."
		"match_not_found":
			return "La carrera ya terminó."
	return "No se pudo completar el pedido (%s)." % code.left(40)


static func describe_cancel(reason: String) -> String:
	match reason:
		"member_offline":
			return "Un integrante se desconectó: se canceló la búsqueda."
		"member_left":
			return "Un integrante salió del grupo: se canceló la búsqueda."
		"member_joined":
			return "Entró un integrante: se canceló la búsqueda."
		"no_capacity":
			return "No hay servidores de carrera libres: se canceló la búsqueda."
	return "Se canceló la búsqueda."


static func clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


func clear_message() -> void:
	_say("", false)


# --- Interno ---

func _protocol_header() -> String:
	return "X-Toybolt-Protocol: %d" % NetProtocol.VERSION


func _request(method: HTTPClient.Method, path: String,
		body: Variant = null) -> HttpJson.Response:
	return await account.backend.request(method, path, body,
			PackedStringArray([_protocol_header()]))


func _act(method: HTTPClient.Method, path: String, body: Variant = null,
		done_text: String = "") -> bool:
	var response: HttpJson.Response = await _request(method, path, body)
	if not response.ok():
		_fail(response)
		return false
	_say(done_text, false)
	return true


## Acción de grupo sin respuesta: el cambio llega por el WebSocket.
func _change(method: HTTPClient.Method, path: String, body: Variant = null) -> bool:
	var done: bool = await _act(method, path, body)
	if realtime.status != Realtime.Status.OPEN:
		await refresh_group()
	return done


func _friend_act(method: HTTPClient.Method, path: String, body: Variant,
		done_text: String) -> bool:
	var done: bool = await _act(method, path, body, done_text)
	if done:
		load_friends()
	return done


# Crear o entrar: nunca dos a la vez.
func _enter_group(path: String, body: Variant) -> bool:
	if busy:
		return false
	busy = true
	var response: HttpJson.Response = await _request(HTTPClient.METHOD_POST, path, body)
	busy = false
	if not response.ok():
		_fail(response)
		if response.error_code() == "already_in_group":
			await refresh_group()
		return false
	_say("", false)
	_apply_group(response.data, "")
	return true


func _fail(response: HttpJson.Response) -> void:
	var code: String = response.error_code()
	if code.is_empty():
		code = "bad_response"
	if code == "cooldown":
		var error: Variant = response.object().get("error")
		var seconds: int = SocialData.integer(
				(error as Dictionary).get("retryAfterSeconds") if error is Dictionary else null,
				0, 86400, 0)
		_cooldown_until = Time.get_ticks_msec() + seconds * 1000
	_say(describe(code), true)


func _say(text: String, error: bool) -> void:
	message = text
	message_is_error = error
	status_changed.emit()


func _on_account_changed() -> void:
	# Solo al pasar a en línea; la conexión después se mantiene sola.
	if auto_connect and account.backend != null and account.is_online() \
			and realtime.status == Realtime.Status.OFF:
		realtime.start()


func _load_settings() -> void:
	if not FileAccess.file_exists(settings_path):
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(settings_path)) != OK \
			or not parser.data is Dictionary \
			or (parser.data as Dictionary).get("version") != float(SETTINGS_VERSION):
		return
	var data: Dictionary = parser.data
	chat_enabled = data.get("chat") != false
	if data.get("muted") is Array:
		for item: Variant in (data["muted"] as Array).slice(0, MUTED_LIMIT):
			if not SocialData.id(item).is_empty():
				muted[item] = true


func _save_settings() -> void:
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": SETTINGS_VERSION, "chat": chat_enabled,
				"muted": muted.keys()}))
