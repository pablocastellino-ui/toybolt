extends "res://presentation/race_source.gd"
## Carrera en línea: el predictor mantiene lo que se dibuja y el servidor decide.

const PlayerInput: GDScript = preload("res://presentation/player_input.gd")

var client: NetClient
var predictor: NetPredictor
## Con el menú abierto el vehículo queda sin controles.
var muted: bool = false

var _input: PlayerInput = PlayerInput.new()


func _init(net_client: NetClient, sim_world: SimWorld, definition: TrackDefinition,
		autopilot: bool) -> void:
	online = true
	client = net_client
	world = sim_world
	track = definition
	predictor = NetPredictor.new(client, world, track)
	config = predictor.config
	state = predictor.state
	player_id = predictor.own_id
	category = client.race_info["category"]
	_input.autopilot = autopilot
	client.input_provider = _provide
	client.events_received.connect(predictor.add_server_events)


func close() -> void:
	client.events_received.disconnect(predictor.add_server_events)
	client.input_provider = Callable()


func paint_of(id: int) -> int:
	return client.race_info["participants"][id]["color"]


func is_bot(id: int) -> bool:
	return not client.race_info["participants"][id]["player"]


func tag_of(id: int) -> String:
	return " BOT" if is_bot(id) else ""


func frame(delta: float) -> Array[RaceEvent]:
	predictor.update(delta)
	return predictor.pop_events()


func previous(id: int) -> VehicleState:
	return predictor.previous(id)


func previous_movable(index: int) -> MovableState:
	return predictor.previous_movable(index)


func movable_offset(index: int) -> Vector3:
	return predictor.movable_offset(index)


func movable_rotation(index: int) -> Quaternion:
	return predictor.movable_rotation(index)


func weight() -> float:
	return client.step_fraction()


func view_offset(id: int) -> Vector3:
	return predictor.view_offset(id)


func view_rotation(id: int) -> Quaternion:
	return predictor.view_rotation(id)


func _provide(tick: int) -> VehicleInput:
	predictor.advance_to(tick - 1)
	if muted and not _input.autopilot:
		return VehicleInput.new()
	_input.mouse_stick = mouse_stick
	return _input.read(self, SimClock.TICK_DELTA, tick)
