extends SceneTree
## Prueba de grupos y partidas contra un backend real, sin interfaz. Varios jugadores en un
## proceso, cada uno con su cuenta y su NetClient. Una línea JSON por paso; sale con 0 o 1.
## Uso: --headless --script res://tools/social_probe.gd -- --scenario=cross|reconnect|public|social
##   [--api-url=URL] [--store-url=URL] [--store2-url=URL]

const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const Realtime: GDScript = preload("res://platform/realtime.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

const RACE_SECONDS: float = 400.0


class Player:
	extends RefCounted
	var name: String
	var account: Account
	var social: Social
	var offer: Dictionary = {}
	var client: NetClient = null
	var predictor: NetPredictor = null
	var track: TrackDefinition = null
	var builder: TrackBuilder = null
	var world: SimWorld = null
	var rows: Array = []
	var closed: String = ""


var _players: Array[Player] = []
var _failed: bool = false
var _previous_usec: int = 0
var _api_url: String = "http://127.0.0.1:5080"
var _store_urls: Dictionary[String, String] = {
	"fake": "http://127.0.0.1:5081", "fake2": "http://127.0.0.1:5083"}


func _initialize() -> void:
	var scenario: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scenario="):
			scenario = argument.trim_prefix("--scenario=")
		elif argument.begins_with("--api-url="):
			_api_url = argument.trim_prefix("--api-url=")
		elif argument.begins_with("--store-url="):
			_store_urls["fake"] = argument.trim_prefix("--store-url=")
		elif argument.begins_with("--store2-url="):
			_store_urls["fake2"] = argument.trim_prefix("--store2-url=")
	Engine.max_fps = 60
	_previous_usec = Time.get_ticks_usec()
	_run.call_deferred(scenario)


func _process(_delta: float) -> bool:
	var now: int = Time.get_ticks_usec()
	var delta: float = (now - _previous_usec) / 1000000.0
	_previous_usec = now
	for player: Player in _players:
		if player.client == null:
			continue
		player.client.update(delta)
		if player.predictor != null:
			player.predictor.update(delta)
			player.predictor.pop_events()
	return false


func _run(scenario: String) -> void:
	await process_frame
	match scenario:
		"cross":
			await _race_scenario(false)
		"reconnect":
			await _race_scenario(true)
		"public":
			await _public()
		"social":
			await _social_scenario()
		_:
			_step("scenario", false, {"error": "escenario desconocido"})
	# Se sale de los grupos para que otra corrida empiece limpia.
	for player: Player in _players:
		if player.client != null:
			player.client.leave()
			player.client = null
		if player.social.in_group():
			await player.social.leave_group()
		# Sin referencias cruzadas, para salir sin objetos vivos.
		player.predictor = null
		player.world = null
		player.track = null
		player.rows = []
	_players.clear()
	for child: Node in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failed else 0)


# --- Escenarios ---

func _race_scenario(drop: bool) -> void:
	var ana: Player = await _enter("ana", "fake")
	var beto: Player = await _enter("beto", "fake2")
	if ana == null or beto == null or not await _group(ana, [beto]):
		return
	var set_up: bool = await ana.social.update_settings(
			{"mode": "private", "track": "test_track", "laps": 1, "participants": 2})
	if not _step("settings", set_up, _error(ana)) or not await _start(ana, [ana, beto]):
		return
	for player: Player in [ana, beto]:
		_connect_race(player)
	if drop:
		if not _step("racing", await _until(func() -> bool:
				return beto.client != null and beto.client.state.phase == RaceState.Phase.RUNNING \
				and beto.client.state.tick > 600, 60.0)):
			return
		# Se descarta sin avisar, como un cliente que se cierra.
		var id: String = beto.offer["id"]
		beto.predictor = null
		beto.client = null
		await create_timer(4.0).timeout
		var ticket: PackedByteArray = await beto.social.renew_ticket(id)
		if not _step("new_ticket", not ticket.is_empty(), _error(beto)):
			return
		beto.offer["ticket"] = ticket
		_connect_race(beto)
		_step("resumed", await _until(func() -> bool:
				return beto.client != null and beto.client.status == NetClient.Status.RACING, 30.0),
				{"closed": beto.closed})
	_step("race_rows", await _until(func() -> bool:
			return not ana.rows.is_empty() and not beto.rows.is_empty(), RACE_SECONDS),
			{"closed": ana.closed + beto.closed})
	var reported: Callable = func(player: Player) -> bool:
		return player.social.last_result.get("matchId") == player.offer["id"] \
				and player.social.last_result.get("outcome") == "finished"
	_step("result_finished", await _until(func() -> bool:
			return reported.call(ana) and reported.call(beto), 30.0),
			{"ana": ana.social.last_result, "beto": beto.social.last_result})
	_step("still_grouped", await _until(func() -> bool:
			return _same_group([ana, beto]) and ana.social.group["status"] == "menu", 30.0),
			{"status": ana.social.group.get("status", "")})


func _public() -> void:
	var ana: Player = await _enter("ana", "fake")
	var beto: Player = await _enter("beto", "fake2")
	var carla: Player = await _enter("carla", "fake")
	if ana == null or beto == null or carla == null or not await _group(ana, [beto]) \
			or not await _group(carla, []):
		return
	for leader: Player in [ana, carla]:
		if not _step("public_" + leader.name,
				await leader.social.update_settings({"mode": "public"}), _error(leader)):
			return
	for player: Player in [ana, beto, carla]:
		await player.social.set_ready(true)
	for leader: Player in [ana, carla]:
		await _until(func() -> bool: return _all_ready(leader), 10.0)
		if not _step("search_" + leader.name, await leader.social.start_search(), _error(leader)):
			return
	var all: Array[Player] = [ana, beto, carla]
	if not _step("match", await _until(func() -> bool:
			return all.all(func(player: Player) -> bool: return not player.offer.is_empty()),
			90.0)):
		return
	var ids: Array = all.map(func(player: Player) -> String: return player.social.my_id())
	_step("same_race", all.all(func(player: Player) -> bool:
			return player.offer["id"] == ana.offer["id"]))
	var seated: Array = ana.offer["players"].map(
			func(entry: Dictionary) -> String: return entry["playerId"])
	_step("nobody_apart", ids.all(func(id: String) -> bool: return seated.has(id)),
			{"players": seated.size()})
	_step("sixteen", ana.offer["participants"] == RaceConfig.MAX_PARTICIPANTS
			and ana.offer["track"] == "kitchen",
			{"participants": ana.offer["participants"]})
	for player: Player in all:
		_connect_race(player)
	_step("race_started", await _until(func() -> bool:
			return all.all(func(player: Player) -> bool:
				return player.client != null and player.client.status == NetClient.Status.RACING \
				and player.client.race_info["participants"].size() \
				== RaceConfig.MAX_PARTICIPANTS), 90.0),
			{"closed": ana.closed + beto.closed + carla.closed})
	await create_timer(2.0).timeout
	for player: Player in all:
		player.client.leave()
		player.social.finish_match(player.offer["id"])
		player.predictor = null
		player.client = null
	_step("back_to_menu", await _until(func() -> bool:
			return all.all(func(player: Player) -> bool:
				return player.social.group.get("status") == "menu"), 90.0),
			{"ana": ana.social.group.get("status", ""),
					"carla": carla.social.group.get("status", "")})


func _social_scenario() -> void:
	var ana: Player = await _enter("ana", "fake")
	var beto: Player = await _enter("beto", "fake2")
	var carla: Player = await _enter("carla", "fake")
	if ana == null or beto == null or carla == null:
		return
	_step("friend_request", await ana.social.add_friend_code(beto.social.friend_code()),
			_error(ana))
	await beto.social.load_friends()
	_step("friend_incoming", _has_person(beto.social.incoming, ana))
	_step("friend_accept", await beto.social.accept_friend(ana.social.my_id()), _error(beto))
	await ana.social.load_friends()
	_step("friends", _has_person(ana.social.friends, beto))

	if not _step("create", await ana.social.create_group(), _error(ana)):
		return
	_step("game_invite_sent", await ana.social.invite_player(beto.social.my_id()), _error(ana))
	if not _step("game_invite", await _until(func() -> bool:
			return not beto.social.pending_invites().is_empty(), 10.0)):
		return
	_step("game_invite_accept",
			await beto.social.accept_invite(beto.social.pending_invites()[0]), _error(beto))

	await ana.account.load_friends()
	var target: String = ""
	for friend: PlatformService.Friend in ana.account.friends:
		if friend.id == "carla" or friend.display_name.to_lower() == "carla":
			target = friend.id
	if not _step("store_friend", not target.is_empty()):
		return
	_step("store_invite_sent", await ana.social.invite_store_friend(target), _error(ana))
	var from_store: Callable = func() -> Array:
		return carla.social.pending_invites().filter(
				func(entry: Dictionary) -> bool: return entry["source"] == "store")
	for attempt: int in 20:
		await carla.account.poll_invites()
		if not from_store.call().is_empty():
			break
		await create_timer(0.25).timeout
	if not _step("store_invite", not from_store.call().is_empty()):
		return
	_step("store_invite_accept",
			await carla.social.accept_invite(from_store.call()[0]), _error(carla))
	_step("three", await _until(func() -> bool:
			return _same_group([ana, beto, carla]) \
			and ana.social.group["members"].size() == 3, 10.0))

	_step("chat_sent", await beto.social.send_chat("hola equipo"), _error(beto))
	_step("chat_received", await _until(func() -> bool:
			return _has_chat(ana, "hola equipo") and _has_chat(carla, "hola equipo"), 10.0))
	_step("block", await carla.social.block(beto.social.my_id()), _error(carla))
	_step("chat_after_block", await beto.social.send_chat("segundo"), _error(beto))
	await _until(func() -> bool: return _has_chat(ana, "segundo"), 10.0)
	await create_timer(1.0).timeout
	_step("blocked_not_delivered",
			_has_chat(ana, "segundo") and not _has_chat(carla, "segundo"))

	_step("kick", await ana.social.kick(carla.social.my_id()), _error(ana))
	_step("kicked", await _until(func() -> bool: return not carla.social.in_group(), 10.0))
	_step("leader_leaves", await ana.social.leave_group(), _error(ana))
	_step("succession", await _until(func() -> bool: return beto.social.is_leader(), 10.0))
	await carla.social.unblock(beto.social.my_id())


# --- Pasos comunes ---

func _enter(user: String, store: String) -> Player:
	var player := Player.new()
	player.name = user
	player.account = Account.from_arguments(PackedStringArray(["--store=" + store,
			"--store-user=" + user, "--api-url=" + _api_url,
			"--store-url=" + _store_urls[store]]))
	player.account.set("_autostart", false)
	player.social = player.account.social
	player.social.settings_path = "user://social_probe_%s.json" % user
	player.social.match_received.connect(func(info: Dictionary) -> void:
		if player.offer.is_empty():
			player.offer = info.duplicate())
	root.add_child(player.account)
	await player.account.connect_account()
	var connected: bool = player.account.is_online() and await _until(func() -> bool:
		return player.social.realtime.status == Realtime.Status.OPEN, 15.0)
	if not _step("login_" + user, connected, {"error": player.account.problem}):
		return null
	_players.append(player)
	# El primer estado puede traer un grupo de una corrida anterior.
	await create_timer(0.5).timeout
	if player.social.in_group():
		await player.social.leave_group()
	return player


func _group(leader: Player, others: Array[Player]) -> bool:
	if not _step("create_" + leader.name, await leader.social.create_group(), _error(leader)):
		return false
	for other: Player in others:
		if not _step("join_" + other.name,
				await other.social.join_code(leader.social.group["code"]), _error(other)):
			return false
	var size: int = others.size() + 1
	return _step("members_" + leader.name, await _until(func() -> bool:
		return leader.social.group.get("members", []).size() == size, 10.0))


func _start(leader: Player, all: Array[Player]) -> bool:
	for player: Player in all:
		await player.social.set_ready(true)
	await _until(func() -> bool: return _all_ready(leader), 10.0)
	if not _step("start", await leader.social.start_search(), _error(leader)):
		return false
	return _step("match", await _until(func() -> bool:
		return all.all(func(player: Player) -> bool: return not player.offer.is_empty()), 60.0),
		_error(leader))


func _connect_race(player: Player) -> void:
	var client := NetClient.new()
	player.client = client
	player.closed = ""
	client.input_provider = _drive.bind(player)
	client.race_started.connect(func(info: Dictionary) -> void:
		var solid: bool = info["category"] == VehicleState.Category.GROUND
		player.builder.set_terrain(info["terrain"], solid)
		player.predictor = NetPredictor.new(player.client, player.world, player.track))
	client.events_received.connect(func(events: Array[RaceEvent]) -> void:
		if player.predictor != null:
			player.predictor.add_server_events(events))
	client.result_received.connect(func(rows: Array[Dictionary]) -> void: player.rows = rows)
	client.closed.connect(func(reason: String) -> void: player.closed = reason)
	# La pista se carga antes de marcarse listo.
	client.connection_changed.connect(func(online: bool) -> void:
		if not online:
			return
		if player.track == null:
			var track: TrackBuilder = TrackRegistry.scene(player.client.track_id).instantiate()
			root.add_child(track)
			player.builder = track
			player.track = track.build()
			player.track.prepare()
			player.world = track.create_world()
			await physics_frame
			await physics_frame
		if player.client != null:
			player.client.set_ready(true))
	client.connect_to_match(player.offer["host"], player.offer["port"],
			player.offer["certificate"], player.offer["ticket"], 0,
			_players.find(player))


func _drive(tick: int, player: Player) -> VehicleInput:
	if player.predictor == null:
		return VehicleInput.new()
	player.predictor.advance_to(tick - 1)
	var vehicle: VehicleState = player.predictor.state.vehicles[player.client.my_id]
	var config: RaceConfig = player.predictor.config
	var input: VehicleInput = PathFollower.drive(vehicle,
			config.tuning_for(vehicle.category), config.participants[vehicle.id].stats,
			player.track, 0.0, -1.0)
	input.respawn = vehicle.checkpoint_missed
	return input


func _until(condition: Callable, seconds: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await process_frame
	return true


func _all_ready(leader: Player) -> bool:
	return leader.social.in_group() and leader.social.group["members"].all(
			func(member: Dictionary) -> bool: return member["ready"])


func _same_group(players: Array) -> bool:
	return players.all(func(player: Player) -> bool:
		return player.social.in_group() \
				and player.social.group["id"] == players[0].social.group.get("id"))


func _has_person(people: Array[Dictionary], player: Player) -> bool:
	return people.any(func(person: Dictionary) -> bool:
		return person["playerId"] == player.social.my_id())


func _has_chat(player: Player, text: String) -> bool:
	return player.social.chat.any(func(entry: Dictionary) -> bool: return entry["text"] == text)


func _error(player: Player) -> Dictionary:
	return {"error": player.social.message} if player.social.message_is_error else {}


func _step(name: String, ok: bool, extra: Dictionary = {}) -> bool:
	var line: Dictionary = {"step": name, "ok": ok}
	if not ok:
		line.merge(extra)
	print(JSON.stringify(line))
	_failed = _failed or not ok
	return ok
