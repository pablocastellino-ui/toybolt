class_name RaceProgress
extends RefCounted
## Avance en la pista: puntos de control, vueltas, sentido contrario y clasificación.

## Velocidad en contra a partir de la cual se cuenta sentido contrario.
const WRONG_WAY_SPEED: float = 4.0
## Margen lateral sobre la media calzada en el que un punto de control cuenta.
const GATE_MARGIN: float = 3.0
## Retroceso máximo tras un punto de control que se mide como distancia negativa.
const BACKTRACK: float = 40.0


static func update(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, events: Array[RaceEvent]) -> void:
	var old: float = vehicle.track_offset
	vehicle.track_offset = track.closest_offset_near(vehicle.position, old)
	if vehicle.is_finished() or vehicle.respawn_ticks > 0:
		vehicle.wrong_way_ticks = 0
		return
	var delta: float = track.offset_delta(old, vehicle.track_offset)
	var against: float = -vehicle.linear_velocity.dot(track.direction_at(vehicle.track_offset))
	if delta < 0.0 and against > WRONG_WAY_SPEED:
		vehicle.wrong_way_ticks += 1
	else:
		vehicle.wrong_way_ticks = 0
	if delta > 0.0:
		_cross(state, config, track, vehicle, old, delta, events)


static func laps_completed(vehicle: VehicleState, track: TrackDefinition) -> int:
	return maxi(0, vehicle.checkpoints_passed - 1) / track.checkpoints.size()


## Distancia recorrida desde el último punto de control que cuenta.
static func segment_distance(vehicle: VehicleState, track: TrackDefinition) -> float:
	var length: float = track.length()
	var count: int = track.checkpoints.size()
	var next: float = track.checkpoints[vehicle.checkpoints_passed % count]
	if vehicle.checkpoints_passed == 0:
		return -fposmod(next - vehicle.track_offset, length)
	var last: float = track.checkpoints[(vehicle.checkpoints_passed - 1) % count]
	var behind: float = fposmod(last - vehicle.track_offset, length)
	if behind < BACKTRACK:
		return -behind
	var distance: float = fposmod(vehicle.track_offset - last, length)
	var segment: float = fposmod(next - last, length) if count > 1 else length
	return distance if distance <= segment else 0.0


## Llegados por orden de llegada; el resto por control y distancia. El id desempata.
static func rank(state: RaceState, track: TrackDefinition) -> void:
	var order: Array[VehicleState] = state.vehicles.duplicate()
	var distances: PackedFloat32Array = PackedFloat32Array()
	for vehicle: VehicleState in state.vehicles:
		distances.append(segment_distance(vehicle, track))
	order.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		if a.is_finished() != b.is_finished():
			return a.is_finished()
		if a.is_finished() and a.finish_tick != b.finish_tick:
			return a.finish_tick < b.finish_tick
		if not a.is_finished():
			if a.checkpoints_passed != b.checkpoints_passed:
				return a.checkpoints_passed > b.checkpoints_passed
			if distances[a.id] != distances[b.id]:
				return distances[a.id] > distances[b.id]
		return a.id < b.id)
	for index: int in order.size():
		order[index].race_position = index + 1


static func _cross(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, old: float, delta: float, events: Array[RaceEvent]) -> void:
	var count: int = track.checkpoints.size()
	var next: int = vehicle.checkpoints_passed % count
	if _passes(track, old, delta, track.checkpoints[next]):
		if _inside_gate(track, vehicle):
			_count(state, config, track, vehicle, next, events)
		else:
			_miss(state, vehicle, next, events)
	elif count > 2 and _passes(track, old, delta, track.checkpoints[(next + 1) % count]):
		_miss(state, vehicle, next, events)


static func _passes(track: TrackDefinition, old: float, delta: float, point: float) -> bool:
	var ahead: float = fposmod(point - old, track.length())
	return ahead > 0.0 and ahead <= delta


static func _inside_gate(track: TrackDefinition, vehicle: VehicleState) -> bool:
	var relative: Vector3 = vehicle.position - track.point_at(vehicle.track_offset)
	return absf(relative.dot(track.side_at(vehicle.track_offset))) \
			<= track.half_width + GATE_MARGIN \
			and relative.y <= track.corridor_max_height + GATE_MARGIN \
			and relative.y >= -GATE_MARGIN


static func _miss(state: RaceState, vehicle: VehicleState, checkpoint: int,
		events: Array[RaceEvent]) -> void:
	if vehicle.checkpoint_missed:
		return
	vehicle.checkpoint_missed = true
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.CHECKPOINT_MISSED, vehicle.id,
			vehicle.position, checkpoint))


static func _count(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, checkpoint: int, events: Array[RaceEvent]) -> void:
	vehicle.checkpoints_passed += 1
	vehicle.checkpoint_missed = false
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.CHECKPOINT_PASSED, vehicle.id,
			vehicle.position, checkpoint))
	if checkpoint != 0 or vehicle.checkpoints_passed == 1:
		return
	var laps: int = laps_completed(vehicle, track)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.LAP_COMPLETED, vehicle.id,
			vehicle.position, laps))
	if laps < config.laps:
		return
	vehicle.finish_tick = state.tick
	vehicle.inventory.clear()
	vehicle.bubble_ticks = 0
	var place: int = 0
	for other: VehicleState in state.vehicles:
		place += int(other.is_finished())
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.VEHICLE_FINISHED, vehicle.id,
			vehicle.position, place))
