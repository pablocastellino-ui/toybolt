class_name NetPredictor
extends RefCounted
## Carrera predicha en el paso local, que es lo que se dibuja. El vehículo propio
## responde al instante y se repite si el servidor difiere; los rivales se llevan
## al presente y se corrigen sin volver a simularlos cuando la diferencia es chica.

## Diferencias con el servidor a partir de las cuales se repite el vehículo propio.
const POSITION_THRESHOLD: float = 0.05
const VELOCITY_THRESHOLD: float = 1.5
const HEIGHT_THRESHOLD: float = 0.05
const ANGLE_THRESHOLD: float = 0.02
## Con diferencias mayores, a un rival se lo vuelve a simular.
const RIVAL_POSITION_LIMIT: float = 3.0
const RIVAL_VELOCITY_LIMIT: float = 12.0
## Rival a esta distancia: el paso cuenta como choque cercano en las medidas.
const CONTACT_DISTANCE: float = 8.0
const MAX_STEPS_PER_UPDATE: int = 30
## Contadores que, si difieren, obligan a repetir.
const COUNTERS: Array[StringName] = [&"drift_ticks", &"turbo_ticks", &"armor_ticks",
	&"slow_ticks", &"respawn_ticks", &"immunity_ticks", &"integrity", &"inventory",
	&"finish_tick", &"checkpoints_passed", &"use_held", &"bump_ticks", &"air_ticks",
	&"bounce_ticks", &"must_return", &"stagger_ticks", &"smoke_ticks",
	&"gun_ticks", &"tilt_ticks", &"falling", &"flare_ticks", &"strike_ticks",
	&"dash_ticks"]

var config: RaceConfig
var world: SimWorld
var track: TrackDefinition
var state: RaceState = RaceState.new()
var own_id: int = 0
var stats: NetPredictStats = NetPredictStats.new()

var _client: NetClient
var _source: RaceState = null
var _history: NetHistory
## Tras moverse y antes de chocar: contra esto se repiten los choques.
var _moved: NetHistory
var _smoothing: NetSmoothing
var _filter: NetEventFilter = NetEventFilter.new()
var _props: NetPredictedProps
var _movables: NetMovables
## Último estado del servidor ya procesado; -1 hasta el primero.
var _server_tick: int = -1
var _inputs: Array[VehicleInput] = []
var _own_inputs: Array[VehicleInput] = []
var _own_input_ticks: PackedInt64Array = PackedInt64Array()
var _server_missiles: Array[MissileState] = []
var _events: Array[RaceEvent] = []
var _contact_until: int = -1


func _init(client: NetClient, sim_world: SimWorld, definition: TrackDefinition) -> void:
	_client = client
	world = sim_world
	track = definition
	own_id = client.my_id
	config = NetRaceSetup.create(client.race_info)
	# La carrera local solo sirve para colocar la salida.
	var grid := RaceSimulation.new(config, world, track)
	state = grid.state
	state.phase = RaceState.Phase.COUNTDOWN
	_history = NetHistory.new(state.vehicles.size())
	_moved = NetHistory.new(state.vehicles.size())
	_smoothing = NetSmoothing.new(state.vehicles.size())
	_props = NetPredictedProps.new(config, own_id)
	_movables = NetMovables.new(track.movables, state.movables)
	_own_inputs.resize(NetHistory.SIZE)
	_own_input_ticks.resize(NetHistory.SIZE)
	_own_input_ticks.fill(-1)
	for vehicle: VehicleState in state.vehicles:
		_inputs.append(VehicleInput.new())


## Llamar una vez por fotograma, después de NetClient.update.
func update(delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	advance_to(_client.local_tick)
	_smoothing.decay(delta)
	_movables.smoothing.decay(delta)
	if _server_tick >= 0 and _client.online and state.phase == RaceState.Phase.RUNNING:
		stats.update_usec.append(Time.get_ticks_usec() - started)


## Aplica lo recibido y simula hasta el paso pedido.
func advance_to(tick: int) -> void:
	if _client.state != _source:
		# Carrera nueva o reconexión: el próximo estado reemplaza todo.
		_source = _client.state
		_server_tick = -1
	if _client.status == NetClient.Status.RACING and _client.own_state != null \
			and _client.own_state_tick != _server_tick:
		_reconcile()
	if _client.state.phase == RaceState.Phase.FINISHED:
		state.phase = RaceState.Phase.FINISHED
		return
	if _server_tick < 0 or not _client.online:
		return
	var steps: int = 0
	while state.tick < mini(tick, _server_tick + NetHistory.SIZE - 1) \
			and steps < MAX_STEPS_PER_UPDATE:
		_step()
		steps += 1


## Hechos del servidor: se descartan los que la predicción ya mostró.
func add_server_events(events: Array[RaceEvent]) -> void:
	for event: RaceEvent in events:
		if _filter.accept(event):
			_events.append(event)


## Hechos para mostrar desde la última llamada.
func pop_events() -> Array[RaceEvent]:
	var result: Array[RaceEvent] = _events
	_events = []
	return result


## Estado del paso anterior, para interpolar.
func previous(id: int) -> VehicleState:
	var before: VehicleState = _history.at(id, state.tick - 1)
	return state.vehicles[id] if before == null else before


func view_offset(id: int) -> Vector3:
	return _smoothing.offsets[id]


func view_rotation(id: int) -> Quaternion:
	return _smoothing.rotations[id]


## Estado del paso anterior de un obstáculo, para interpolar.
func previous_movable(index: int) -> MovableState:
	return _movables.at(state.movables, index, state.tick - 1)


func movable_offset(index: int) -> Vector3:
	return _movables.smoothing.offsets[index]


func movable_rotation(index: int) -> Quaternion:
	return _movables.smoothing.rotations[index]


func _reconcile() -> void:
	var server: RaceState = _client.state
	var tick: int = _client.own_state_tick
	# Atrasado respecto del servidor o adelantado de más (salto de reloj): se parte de él.
	var snap: bool = _server_tick < 0 or state.tick < tick or _client.local_tick < state.tick
	_server_tick = tick
	for id: int in _client.vehicle_inputs.size():
		_inputs[id] = NetPredictionStep.rival_input(_client.vehicle_inputs[id])
	state.finish_deadline = server.finish_deadline
	state.capsule_ticks = server.capsule_ticks.duplicate()
	_server_missiles = server.missiles
	if snap:
		_snap(tick)
	else:
		# Primero los rivales: la repetición del propio choca contra lo más nuevo.
		for vehicle: VehicleState in server.vehicles:
			if vehicle.id != own_id:
				_correct_rival(vehicle, tick)
		_movables.correct(state.movables, server.movables, tick, state.tick, stats)
		_correct_own(tick)
		state.hazards = _props.hazards_at(server.hazards, _client.server_tick, state.tick,
				state.hazards)
	state.missiles = _props.missiles_at(_server_missiles, tick, state.tick)


func _snap(tick: int) -> void:
	_history.clear()
	_moved.clear()
	for vehicle: VehicleState in _client.state.vehicles:
		var fresh: VehicleState = _client.own_state.duplicate_state() if vehicle.id == own_id \
				else NetPredictionStep.prepare_rival(vehicle, _inputs[vehicle.id])
		var old: VehicleState = state.vehicles[vehicle.id]
		if tick > 1 and _smoothing.correct(vehicle.id, old, fresh) and state.tick > 0:
			# Tras un corte o un salto de reloj es inevitable: se cuenta aparte.
			stats.resync_snaps += 1
		state.vehicles[vehicle.id] = fresh
		_history.put(tick, fresh)
	state.tick = tick
	state.phase = _phase_at(tick)
	_movables.reset(state.movables, _client.state.movables, tick)
	_props.forget_after(tick)
	state.hazards = _props.hazards_at(_client.state.hazards, _client.server_tick, tick)


func _correct_own(tick: int) -> void:
	var server: VehicleState = _client.own_state
	var predicted: VehicleState = _history.at(own_id, tick)
	var contact: bool = _near_rival(server, tick)
	if predicted != null:
		stats.own_error(predicted.position.distance_to(server.position), contact)
		if not _differs(predicted, server):
			state.vehicles[own_id].race_position = server.race_position
			return
	var old: VehicleState = state.vehicles[own_id]
	var vehicle: VehicleState = server.duplicate_state()
	_history.put(tick, vehicle)
	_props.forget_after(tick)
	var hazards: Array[HazardPatch] = _props.hazards_at(_client.state.hazards, _client.server_tick, tick)
	for step: int in range(tick + 1, state.tick + 1):
		var others: Array[VehicleState] = []
		for id: int in state.vehicles.size():
			var other: VehicleState = vehicle if id == own_id else _moved.at(id, step)
			if other == null:
				other = _history.at(id, step)
			others.append(state.vehicles[id] if other == null else other)
		_move_own(vehicle, step)
		_moved.put(step, vehicle)
		if step > config.countdown_ticks:
			NetPredictionStep.collide(others, own_id, config, world, step, false)
			_replay_movables(vehicle, step)
			_own_effects(others, hazards, step, false)
		_history.put(step, vehicle)
	state.vehicles[own_id] = vehicle
	var shift: float = old.position.distance_to(vehicle.position)
	if predicted != null:
		stats.correction(shift, contact)
	if _smoothing.correct(own_id, old, vehicle):
		stats.snap(true, _respawning(old, vehicle))


func _correct_rival(server: VehicleState, tick: int) -> void:
	var id: int = server.id
	var predicted: VehicleState = _history.at(id, tick)
	var fresh: VehicleState = NetPredictionStep.prepare_rival(server, _inputs[id])
	var old: VehicleState = state.vehicles[id]
	if predicted != null:
		stats.rival_errors.append(predicted.position.distance_to(fresh.position))
	var current: VehicleState
	if predicted == null or fresh.respawn_ticks > 0 or predicted.respawn_ticks > 0 \
			or fresh.is_finished() != predicted.is_finished() \
			or predicted.position.distance_to(fresh.position) > RIVAL_POSITION_LIMIT \
			or predicted.linear_velocity.distance_to(fresh.linear_velocity) \
					> RIVAL_VELOCITY_LIMIT:
		current = _resimulate(fresh, tick)
	else:
		current = _propagate(predicted, fresh, old, tick)
	state.vehicles[id] = current
	if _smoothing.correct(id, old, current):
		stats.snap(false, _respawning(old, current))


# Lleva la diferencia del paso del servidor a todos los pasos ya predichos.
func _propagate(predicted: VehicleState, fresh: VehicleState, old: VehicleState,
		tick: int) -> VehicleState:
	var id: int = fresh.id
	var shift: Vector3 = fresh.position - predicted.position
	var change: Vector3 = fresh.linear_velocity - predicted.linear_velocity
	var turn: Quaternion = (fresh.rotation * predicted.rotation.inverse()).normalized()
	var raise: float = fresh.flight_height - predicted.flight_height
	var ahead: int = state.tick - tick
	for step: int in range(tick + 1, state.tick + 1):
		var steps: int = mini(step - tick, NetPredictionStep.RIVAL_HORIZON)
		var moved: Vector3 = shift + change * steps * SimClock.TICK_DELTA
		for history: NetHistory in [_history, _moved]:
			var entry: VehicleState = history.at(id, step)
			if entry == null:
				continue
			entry.position += moved
			entry.linear_velocity += change
			entry.flight_height += raise
			entry.rotation = (turn * entry.rotation).normalized()
	var current: VehicleState = fresh.duplicate_state()
	_history.put(tick, fresh)
	if ahead == 0:
		return current
	var last: VehicleState = _history.at(id, state.tick)
	var base: VehicleState = old if last == null else last
	current.position = base.position
	current.linear_velocity = base.linear_velocity
	current.rotation = base.rotation
	current.track_offset = base.track_offset
	current.flight_height = base.flight_height
	current.turbo_ticks = maxi(0, fresh.turbo_ticks - ahead)
	current.armor_ticks = maxi(0, fresh.armor_ticks - ahead)
	current.slow_ticks = maxi(0, fresh.slow_ticks - ahead)
	current.flare_ticks = maxi(0, fresh.flare_ticks - ahead)
	current.strike_ticks = maxi(0, fresh.strike_ticks - ahead)
	current.dash_ticks = signi(fresh.dash_ticks) * maxi(0, absi(fresh.dash_ticks) - ahead)
	return current


func _resimulate(fresh: VehicleState, tick: int) -> VehicleState:
	stats.rival_resimulations += 1
	var vehicle: VehicleState = fresh
	_history.put(tick, vehicle)
	for step: int in range(tick + 1, state.tick + 1):
		if step > config.countdown_ticks:
			NetPredictionStep.move_rival(vehicle, _inputs[vehicle.id], step - tick, config,
					world, track)
			_moved.put(step, vehicle)
			var mine: VehicleState = _moved.at(own_id, step)
			if mine != null:
				var away := VehicleState.new()
				away.respawn_ticks = 1
				var pair: Array[VehicleState] = []
				pair.resize(state.vehicles.size())
				pair.fill(away)
				pair[own_id] = mine
				pair[vehicle.id] = vehicle
				NetPredictionStep.collide(pair, vehicle.id, config, world, step, false)
			_progress(vehicle, step)
		_history.put(step, vehicle)
	return vehicle


func _step() -> void:
	var tick: int = state.tick + 1
	state.tick = tick
	state.phase = _phase_at(tick)
	if tick == config.countdown_ticks:
		var start := RaceEvent.new(tick, RaceEvent.Type.COUNTDOWN_ENDED)
		_filter.note(start)
		_events.append(start)
	var own: VehicleState = state.vehicles[own_id]
	var was_waiting: bool = own.respawn_ticks > 0
	var was_hopping: bool = own.bounce_ticks > 0
	if tick > config.countdown_ticks:
		for vehicle: VehicleState in state.vehicles:
			if vehicle.id != own_id:
				NetPredictionStep.move_rival(vehicle, _inputs[vehicle.id], tick - _server_tick,
						config, world, track)
		_move_own(own, tick)
		if not was_hopping and own.bounce_ticks > 0:
			_show(RaceEvent.new(tick, RaceEvent.Type.LANDED, own_id, own.position,
					roundi(own.landing_speed)))
		if was_waiting != (own.respawn_ticks > 0):
			if not was_waiting and own.integrity <= 0:
				_show(RaceEvent.new(tick, RaceEvent.Type.WRECKED, own_id, own.position))
			_show(RaceEvent.new(tick, RaceEvent.Type.RESPAWNED if was_waiting
					else RaceEvent.Type.RESPAWN_STARTED, own_id, own.position,
					own.respawn_cause))
		for vehicle: VehicleState in state.vehicles:
			_moved.put(tick, vehicle)
		for event: RaceEvent in NetPredictionStep.collide(state.vehicles, own_id, config,
				world, tick, true):
			if (event.vehicle_id == own_id or event.other_id == own_id) \
					and not _filter.collided(event.vehicle_id, event.other_id, tick):
				_contact_until = tick + NetEventFilter.WINDOW
				_show(event)
		_step_movables(tick)
		_own_effects(state.vehicles, state.hazards, tick, true)
		for vehicle: VehicleState in state.vehicles:
			if vehicle.id != own_id:
				_progress(vehicle, tick)
		stats.running_ticks += 1
	for vehicle: VehicleState in state.vehicles:
		_history.put(tick, vehicle)
	for missile: MissileState in state.missiles:
		_props.advance(missile, 1)


# Como en el servidor: cada vehículo en orden y después los obstáculos.
func _step_movables(tick: int) -> void:
	if state.movables.is_empty():
		return
	var positions := PackedVector3Array()
	var grid: SpotGrid = track.movable_grid()
	var away: PackedInt32Array = Movables.displaced(state.movables)
	for vehicle: VehicleState in state.vehicles:
		var live: bool = vehicle.id == own_id \
				or tick - _server_tick <= NetPredictionStep.RIVAL_HORIZON
		if vehicle.is_active() and live:
			var impact: MovableImpact = VehicleMovables.collide(
					vehicle, Movables.near(state.movables, grid, away, vehicle.position),
					track.movables, config, world)
			if vehicle.id == own_id:
				var event: RaceEvent = VehicleMovables.event(state, vehicle, impact)
				if event != null:
					_contact_until = tick + NetEventFilter.WINDOW
					_show(event)
		positions.append(vehicle.position)
	Movables.step(state.movables, track.movables, world, SimClock.TICK_DELTA, positions, grid)
	_movables.record(state.movables, tick)


# La repetición choca contra los obstáculos tal como estaban, sin volver a moverlos.
func _replay_movables(vehicle: VehicleState, tick: int) -> void:
	if not vehicle.is_active():
		return
	var near: Array[MovableState] = _movables.copies_near(state.movables, vehicle.position,
			tick - 1)
	if not near.is_empty():
		VehicleMovables.collide(vehicle, near, track.movables, config, world)


func _move_own(vehicle: VehicleState, tick: int) -> void:
	if tick <= config.countdown_ticks:
		return
	NetPredictionStep.move_own(vehicle, _input_at(tick), config, world, track)


# Powerups propios, trampas y progreso, en el orden del servidor. Los hechos solo
# se muestran en los pasos nuevos.
func _own_effects(vehicles: Array[VehicleState], hazards: Array[HazardPatch], tick: int,
		live: bool) -> void:
	var vehicle: VehicleState = vehicles[own_id]
	var input: VehicleInput = _input_at(tick)
	if vehicle.is_finished():
		input = VehicleInput.new()
	var temp := RaceState.new()
	temp.tick = tick
	temp.vehicles = vehicles
	var events: Array[RaceEvent] = []
	PowerupSystem.use(temp, config, track, world, vehicle, input, events)
	PowerupSystem.emit(temp, config, world, vehicle)
	if not temp.missiles.is_empty() or not temp.hazards.is_empty():
		_props.add(tick, temp.missiles, temp.hazards)
		if live:
			state.missiles.append_array(temp.missiles)
		hazards.append_array(temp.hazards)
	# Solo el propio se frena: el daño, las minas y el resto los decide el servidor.
	var alone := RaceState.new()
	alone.tick = tick
	alone.vehicles = [vehicle]
	alone.hazards = hazards
	Hazards.step(alone, config, events)
	var progress: Array[RaceEvent] = []
	RaceProgress.update(temp, config, track, vehicle, progress)
	if not live:
		return
	for event: RaceEvent in events:
		_show(event)


func _progress(vehicle: VehicleState, tick: int) -> void:
	var temp := RaceState.new()
	temp.tick = tick
	temp.vehicles = state.vehicles
	var ignored: Array[RaceEvent] = []
	RaceProgress.update(temp, config, track, vehicle, ignored)


func _show(event: RaceEvent) -> void:
	_filter.note(event)
	_events.append(event)


# La entrada enviada de ese paso; si hay un hueco, la anterior, como el servidor.
func _input_at(tick: int) -> VehicleInput:
	var slot: int = posmod(tick, NetHistory.SIZE)
	var sent: VehicleInput = _client.input_at(tick)
	if sent != null:
		_own_inputs[slot] = sent
		_own_input_ticks[slot] = tick
	if _own_input_ticks[slot] == tick:
		return NetInputCodec.copy(_own_inputs[slot])
	for back: int in range(1, 16):
		var older: int = posmod(tick - back, NetHistory.SIZE)
		if _own_input_ticks[older] == tick - back:
			var repeated: VehicleInput = NetInputCodec.copy(_own_inputs[older])
			repeated.respawn = false
			return repeated
	return VehicleInput.new()


func _phase_at(tick: int) -> RaceState.Phase:
	return RaceState.Phase.COUNTDOWN if tick < config.countdown_ticks \
			else RaceState.Phase.RUNNING


func _near_rival(own: VehicleState, tick: int) -> bool:
	if tick <= _contact_until:
		return true
	for id: int in state.vehicles.size():
		var other: VehicleState = _history.at(id, tick)
		if id != own_id and other != null and other.is_active() \
				and other.position.distance_to(own.position) < CONTACT_DISTANCE:
			return true
	return false


static func _respawning(before: VehicleState, after: VehicleState) -> bool:
	return before.respawn_ticks > 0 or after.respawn_ticks > 0


static func _differs(predicted: VehicleState, server: VehicleState) -> bool:
	if predicted.position.distance_to(server.position) > POSITION_THRESHOLD \
			or predicted.linear_velocity.distance_to(server.linear_velocity) \
					> VELOCITY_THRESHOLD \
			or predicted.knock_velocity.distance_to(server.knock_velocity) \
					> VELOCITY_THRESHOLD \
			or absf(predicted.cruise_speed - server.cruise_speed) > VELOCITY_THRESHOLD \
			or predicted.rotation.angle_to(server.rotation) > ANGLE_THRESHOLD \
			or absf(predicted.flight_height - server.flight_height) > HEIGHT_THRESHOLD:
		return true
	for counter: StringName in COUNTERS:
		if predicted.get(counter) != server.get(counter):
			return true
	return false
