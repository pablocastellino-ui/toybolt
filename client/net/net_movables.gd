class_name NetMovables
extends RefCounted
## Obstáculos sueltos en el cliente: se simulan con las mismas funciones que el
## servidor, se corrigen con lo recibido y lo visual converge como en los rivales.

## Diferencias con el servidor a partir de las cuales se corrige.
const POSITION_THRESHOLD: float = 0.3
const VELOCITY_THRESHOLD: float = 3.0
const ANGLE_THRESHOLD: float = 0.2
## La diferencia de velocidad se extrapola como mucho esto.
const HORIZON: int = 12
## Radio alrededor del vehículo propio que se considera al repetirlo.
const NEAR: float = 25.0

var smoothing: NetSmoothing

var _spots: Array[MovableSpot]
## Copias por paso de los que estaban despiertos: índice * SIZE + paso % SIZE.
var _ring: Array[MovableState] = []
var _ring_ticks: PackedInt64Array = PackedInt64Array()
## Pose dormida anterior al último despertar, y paso en que despertó.
var _rest: Array[MovableState] = []
var _woke: PackedInt64Array = PackedInt64Array()
var _awake: PackedByteArray = PackedByteArray()


func _init(spots: Array[MovableSpot], states: Array[MovableState]) -> void:
	_spots = spots
	smoothing = NetSmoothing.new(states.size())
	_ring.resize(states.size() * NetHistory.SIZE)
	_ring_ticks.resize(_ring.size())
	_ring_ticks.fill(-1)
	_woke.resize(states.size())
	_woke.fill(-1)
	_awake.resize(states.size())
	for state: MovableState in states:
		_rest.append(state.duplicate_state())


## Estado al final de un paso ya simulado; el actual si no cambió desde entonces.
func at(states: Array[MovableState], index: int, tick: int) -> MovableState:
	var slot: int = _slot(index, tick)
	if _ring_ticks[slot] == tick:
		return _ring[slot]
	return _rest[index] if tick < _woke[index] else states[index]


## Guardar tras cada paso.
func record(states: Array[MovableState], tick: int) -> void:
	for index: int in states.size():
		var state: MovableState = states[index]
		if not state.sleeping:
			if _awake[index] == 0:
				_awake[index] = 1
				_woke[index] = tick
			_put(index, tick, state)
		elif _awake[index] == 1:
			_awake[index] = 0
			_put(index, tick, state)
			_rest[index] = state.duplicate_state()


## Copias de los cercanos a un punto, como estaban en ese paso.
func copies_near(states: Array[MovableState], point: Vector3,
		tick: int) -> Array[MovableState]:
	var result: Array[MovableState] = []
	for index: int in states.size():
		if states[index].position.distance_squared_to(point) <= NEAR * NEAR:
			result.append(at(states, index, tick).duplicate_state())
	return result


## Parte de nuevo del servidor, sin suavizar. Lo que no vino llega en la rotación.
func reset(states: Array[MovableState], server: Array[MovableState], tick: int) -> void:
	_ring_ticks.fill(-1)
	_woke.fill(-1)
	for entry: MovableState in server:
		if entry.id < states.size():
			_adopt(states[entry.id], _complete(entry))
			smoothing.reset(entry.id)
	for index: int in states.size():
		_rest[index] = states[index].duplicate_state()
		_awake[index] = 0 if states[index].sleeping else 1
		_put(index, tick, states[index])


## server son los obstáculos recibidos del paso tick; now, el paso predicho.
func correct(states: Array[MovableState], server: Array[MovableState], tick: int, now: int,
		stats: NetPredictStats) -> void:
	for received: MovableState in server:
		var index: int = received.id
		if index >= states.size():
			continue
		var entry: MovableState = _complete(received)
		var past: MovableState = at(states, index, tick)
		if _matches(past, entry):
			continue
		var current: MovableState = states[index]
		var position: Vector3 = current.position
		var rotation: Quaternion = current.rotation
		if entry.sleeping or past.sleeping or current.sleeping:
			_replace(current, index, tick, now, entry)
		else:
			_shift(current, index, tick, now, past.duplicate_state(), entry)
		stats.movable_errors.append(position.distance_to(current.position))
		smoothing.correct_pose(index, position, rotation, current.position, current.rotation)


# Lo que no viaja de un obstáculo en su lugar sale de la pista.
func _complete(received: MovableState) -> MovableState:
	var entry: MovableState = received.duplicate_state()
	if not entry.moved:
		entry.position = _spots[entry.id].position
		entry.rotation = _spots[entry.id].rotation
	return entry


# El cliente no sabía que se movía o que había parado: vale lo del servidor, y la
# historia posterior se rehace para que los próximos estados se comparen bien.
func _replace(current: MovableState, index: int, tick: int, now: int,
		entry: MovableState) -> void:
	for step: int in range(tick, now + 1):
		var guess: MovableState = entry.duplicate_state()
		if not guess.sleeping:
			guess.position += entry.linear_velocity \
					* mini(step - tick, HORIZON) * SimClock.TICK_DELTA
		_put(index, step, guess)
	_adopt(current, _ring[_slot(index, now)])
	_woke[index] = -1
	_awake[index] = 0 if entry.sleeping else 1
	if entry.sleeping:
		_rest[index] = entry.duplicate_state()


# Lleva la diferencia del paso del servidor a todo lo predicho después.
func _shift(current: MovableState, index: int, tick: int, now: int, past: MovableState,
		entry: MovableState) -> void:
	var offset: Vector3 = entry.position - past.position
	var change: Vector3 = entry.linear_velocity - past.linear_velocity
	var spin: Vector3 = entry.angular_velocity - past.angular_velocity
	var turn: Quaternion = entry.rotation * past.rotation.inverse()
	var targets: Array[MovableState] = [current]
	var steps: PackedInt64Array = PackedInt64Array([now])
	for step: int in range(tick, now + 1):
		if _ring_ticks[_slot(index, step)] == step:
			targets.append(_ring[_slot(index, step)])
			steps.append(step)
	for i: int in targets.size():
		var target: MovableState = targets[i]
		target.position += offset \
				+ change * mini(steps[i] - tick, HORIZON) * SimClock.TICK_DELTA
		target.linear_velocity += change
		target.angular_velocity += spin
		target.rotation = (turn * target.rotation).normalized()
		target.moved = true


static func _slot(index: int, tick: int) -> int:
	return index * NetHistory.SIZE + posmod(tick, NetHistory.SIZE)


func _put(index: int, tick: int, state: MovableState) -> void:
	var slot: int = _slot(index, tick)
	_ring[slot] = state.duplicate_state()
	_ring_ticks[slot] = tick


static func _adopt(state: MovableState, entry: MovableState) -> void:
	state.position = entry.position
	state.rotation = entry.rotation
	state.linear_velocity = entry.linear_velocity
	state.angular_velocity = entry.angular_velocity
	state.sleeping = entry.sleeping
	state.moved = entry.moved
	state.rest_ticks = 0
	state.lost_ticks = 0


static func _matches(past: MovableState, entry: MovableState) -> bool:
	return past.sleeping == entry.sleeping \
			and past.position.distance_to(entry.position) <= POSITION_THRESHOLD \
			and past.linear_velocity.distance_to(entry.linear_velocity) <= VELOCITY_THRESHOLD \
			and past.rotation.angle_to(entry.rotation) <= ANGLE_THRESHOLD
