class_name RaceProgress
extends RefCounted
## Avance en la pista: puntos de control, vueltas, sentido contrario y clasificación.

## Velocidad en contra a partir de la cual se cuenta sentido contrario.
const WRONG_WAY_SPEED: float = 6.0
## Margen bajo la curva y sobre el techo de vuelo con el que un punto de control cuenta.
const GATE_MARGIN: float = 3.0
const GATE_TOP_MARGIN: float = 10.0
## Sin barandas, a esta distancia en planta de la curva se busca el tramo más cercano.
const RELOCATE_DISTANCE: float = 40.0
## El tramo encontrado se toma solo si está al menos esta distancia más cerca.
const RELOCATE_GAIN: float = 12.0
## Diferencia de altura admitida entre el vehículo y el tramo nuevo.
const RELOCATE_HEIGHT: float = 6.0
## Pasos entre búsquedas de cada vehículo, repartidos por id.
const RELOCATE_TICKS: int = 15
## Retroceso máximo tras un punto de control que se mide como distancia negativa.
const BACKTRACK: float = 40.0
## Más allá del borde de la calzada en esta distancia, el vehículo está fuera de la pista.
const EXIT_MARGIN: float = 4.0
## Avance que puede ganarse fuera de la pista, descontado lo recorrido, sin que sea acortar.
const MAX_SAVED: float = 100.0
## Desvío lateral con el que un punto de control todavía cuenta (RF-91).
const MAX_STRAY: float = 100.0


static func update(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, events: Array[RaceEvent]) -> void:
	var old: float = vehicle.track_offset
	vehicle.track_offset = track.closest_offset_near(vehicle.position, old)
	if vehicle.is_finished() or vehicle.respawn_ticks > 0 or vehicle.falling:
		vehicle.wrong_way_ticks = 0
		return
	var relocated: bool = (state.tick + vehicle.id) % RELOCATE_TICKS == 0 \
			and _relocate(track, vehicle)
	var delta: float = track.offset_delta(old, vehicle.track_offset)
	var away: bool = vehicle.exit_offset >= 0.0
	_watch_exit(state, track, vehicle, delta, events)
	if relocated or vehicle.must_return:
		# Un salto de tramo solo cuenta controles si es un desvío permitido; quien debe volver
		# va en contra con razón.
		vehicle.wrong_way_ticks = 0
		if away and not vehicle.must_return:
			_count_passed(state, config, track, vehicle, old, delta, events)
		return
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
	# Lo que se acortó no mejora el puesto.
	var offset: float = vehicle.exit_offset if vehicle.must_return else vehicle.track_offset
	if vehicle.checkpoints_passed == 0:
		return -fposmod(next - offset, length)
	var last: float = track.checkpoints[(vehicle.checkpoints_passed - 1) % count]
	var behind: float = fposmod(last - offset, length)
	if behind < BACKTRACK:
		return -behind
	var distance: float = fposmod(offset - last, length)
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
	else:
		# Cruzar un control de más adelante que el siguiente también es saltárselo.
		for skipped: int in range(1, count >> 1):
			if _passes(track, old, delta, track.checkpoints[(next + skipped) % count]):
				_miss(state, vehicle, next, events)
				break


# Los controles que quedaron en medio de un desvío permitido, en orden.
static func _count_passed(state: RaceState, config: RaceConfig, track: TrackDefinition,
		vehicle: VehicleState, old: float, delta: float, events: Array[RaceEvent]) -> void:
	var count: int = track.checkpoints.size()
	while delta > 0.0 and not vehicle.is_finished():
		var next: int = vehicle.checkpoints_passed % count
		var ahead: float = fposmod(track.checkpoints[next] - old, track.length())
		if ahead <= 0.0 or ahead > delta:
			return
		_count(state, config, track, vehicle, next, events)
		old = track.checkpoints[next]
		delta -= ahead


# Salirse está permitido (RF-85). Volver más adelante de lo que se recorrió es acortar: hay
# que regresar al punto de salida.
static func _watch_exit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		delta: float, events: Array[RaceEvent]) -> void:
	var lateral: float = _flat_distance(vehicle.position, track.point_at(vehicle.track_offset))
	if vehicle.must_return:
		if lateral <= track.gate_half_width \
				and track.offset_delta(vehicle.exit_offset, vehicle.track_offset) <= 0.0:
			vehicle.clear_exit()
			vehicle.checkpoint_missed = false
		return
	var outside: bool = lateral > track.half_width + EXIT_MARGIN
	if vehicle.exit_offset < 0.0:
		if outside:
			vehicle.exit_offset = vehicle.track_offset
		return
	var speed: float = Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length()
	vehicle.exit_saved += delta - speed * SimClock.TICK_DELTA
	if vehicle.exit_saved > MAX_SAVED:
		vehicle.must_return = true
		_miss(state, vehicle, vehicle.checkpoints_passed % track.checkpoints.size(), events)
	elif not outside:
		vehicle.clear_exit()


static func _relocate(track: TrackDefinition, vehicle: VehicleState) -> bool:
	var current: float = _flat_distance(vehicle.position, track.point_at(vehicle.track_offset))
	if current <= RELOCATE_DISTANCE:
		return false
	var height: float = vehicle.position.y
	# Aviones y naves vuelan por encima de su tramo.
	var below: float = RELOCATE_HEIGHT
	if vehicle.category != VehicleState.Category.GROUND:
		below += track.corridor_max_height
	var found: float = track.closest_offset_between(vehicle.position, height - below,
			height + RELOCATE_HEIGHT)
	if found < 0.0 or _flat_distance(vehicle.position, track.point_at(found)) \
			> current - RELOCATE_GAIN:
		return false
	vehicle.track_offset = found
	return true


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _passes(track: TrackDefinition, old: float, delta: float, point: float) -> bool:
	var ahead: float = fposmod(point - old, track.length())
	return ahead > 0.0 and ahead <= delta


static func _inside_gate(track: TrackDefinition, vehicle: VehicleState) -> bool:
	var relative: Vector3 = vehicle.position - track.point_at(vehicle.track_offset)
	return absf(relative.dot(track.side_at(vehicle.track_offset))) \
			<= maxf(track.gate_half_width, MAX_STRAY) \
			and relative.y <= track.corridor_max_height + GATE_TOP_MARGIN \
			and relative.y >= -GATE_MARGIN


static func _miss(state: RaceState, vehicle: VehicleState, checkpoint: int,
		events: Array[RaceEvent]) -> void:
	if vehicle.checkpoint_missed:
		return
	vehicle.checkpoint_missed = true
	# Se desvió de más: el camino de regreso lleva al punto por donde salió.
	vehicle.must_return = vehicle.exit_offset >= 0.0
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
	vehicle.armor_ticks = 0
	vehicle.flare_ticks = 0
	vehicle.strike_ticks = 0
	vehicle.smoke_ticks = 0
	vehicle.gun_ticks = 0
	vehicle.dash_ticks = 0
	var place: int = 0
	for other: VehicleState in state.vehicles:
		place += int(other.is_finished())
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.VEHICLE_FINISHED, vehicle.id,
			vehicle.position, place))
