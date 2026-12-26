class_name BotSteering
extends RefCounted
## Elección de carril: cápsulas, rivales, pegamento y obstáculos fijos.

const WALL_MARGIN: float = 2.0
const CAR_CLEARANCE: float = 2.4
const GLUE_CLEARANCE: float = 3.5
## El barrido va algo elevado para que los cambios de pendiente no lo corten.
const PROBE_LIFT: float = 0.7
const PROBE_BACK: float = 2.0
## Carriles que se prueban, relativos al deseado, cuando hay un obstáculo.
const DODGES: Array[float] = [0.0, 3.0, -3.0, 5.5, -5.5]


static func choose_line(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld) -> void:
	var difficulty: BotDifficulty = config.bot_difficulty
	var limit: float = track.half_width - WALL_MARGIN
	var air: bool = vehicle.category == VehicleState.Category.AIR
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	memory.height = tuning.flight_height
	var wanted: float = memory.lane + memory.line_error
	var spot: CapsuleSpot = _capsule_ahead(vehicle, state, track, difficulty.sight_distance)
	if spot != null:
		var offset: float = track.closest_offset_near(spot.position,
				vehicle.track_offset + _ahead(track, vehicle, spot.position), 4.0)
		var relative: Vector3 = spot.position - track.point_at(offset)
		wanted = relative.dot(track.side_at(offset))
		memory.height = relative.y
	wanted = clampf(wanted, -limit, limit)

	var own: float = (vehicle.position - track.point_at(vehicle.track_offset)) \
			.dot(track.side_at(vehicle.track_offset))
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		wanted = _avoid(vehicle, track, other.position, wanted, own, CAR_CLEARANCE, 10.0, limit)
	for patch: GluePatch in state.glues:
		wanted = _avoid(vehicle, track, patch.position, wanted, own, GLUE_CLEARANCE,
				difficulty.sight_distance, limit)
	memory.lateral = _clear_lane(vehicle, track, world, tuning, wanted, limit,
			memory.height if air else 0.0)


# Distancia por la pista hasta un punto cercano; aproximada con la recta.
static func _ahead(track: TrackDefinition, vehicle: VehicleState, point: Vector3) -> float:
	return (point - vehicle.position).dot(track.direction_at(vehicle.track_offset))


static func _capsule_ahead(vehicle: VehicleState, state: RaceState, track: TrackDefinition,
		sight: float) -> CapsuleSpot:
	var room: bool = vehicle.inventory.size() < PowerupSystem.INVENTORY_SIZE
	var damaged: bool = vehicle.integrity < VehicleState.MAX_INTEGRITY
	var best: CapsuleSpot = null
	var best_cost: float = INF
	for index: int in track.capsules.size():
		var spot: CapsuleSpot = track.capsules[index]
		if state.capsule_ticks[index] > 0 \
				or not (damaged if spot.type == CapsuleSpot.Type.REPAIR else room):
			continue
		var to_spot: Vector3 = spot.position - vehicle.position
		if to_spot.length_squared() > sight * sight:
			continue
		var forward: float = _ahead(track, vehicle, spot.position)
		# Fuera de alcance: detrás, de lado o en otro nivel.
		var reach_height: float = 12.0 if vehicle.category == VehicleState.Category.AIR else 3.0
		if forward < 4.0 or absf(to_spot.y) > reach_height or to_spot.length() > forward * 1.4:
			continue
		var cost: float = to_spot.length()
		if cost < best_cost:
			best_cost = cost
			best = spot
	return best


static func _avoid(vehicle: VehicleState, track: TrackDefinition, obstacle: Vector3,
		wanted: float, own: float, clearance: float, sight: float, limit: float) -> float:
	var to_obstacle: Vector3 = obstacle - vehicle.position
	if to_obstacle.length_squared() > sight * sight or absf(to_obstacle.y) > 3.0:
		return wanted
	var forward: float = _ahead(track, vehicle, obstacle)
	if forward <= 0.5:
		return wanted
	var side: float = own + to_obstacle.dot(track.side_at(vehicle.track_offset))
	if absf(side - wanted) >= clearance:
		return wanted
	var moved: float = side + clearance if wanted >= side else side - clearance
	if absf(moved) > limit:
		moved = side - clearance if moved > 0.0 else side + clearance
	return clampf(moved, -limit, limit)


static func _clear_lane(vehicle: VehicleState, track: TrackDefinition, world: SimWorld,
		tuning: VehicleTuning, wanted: float, limit: float, height: float) -> float:
	var reach: float = 10.0 + vehicle.linear_velocity.length() * 0.4
	var offset: float = vehicle.track_offset
	var relative: Vector3 = vehicle.position - track.point_at(offset)
	var own: float = relative.dot(track.side_at(offset))
	var from_height: float = relative.y + PROBE_LIFT
	var to_height: float = (height if vehicle.category == VehicleState.Category.AIR
			else relative.y) + PROBE_LIFT
	# Se sale desde atrás: el barrido ignora lo que ya está tocando.
	var start: Vector3 = _lane_point(track, offset - PROBE_BACK, own, from_height)
	for dodge: float in DODGES:
		var lane: float = clampf(wanted + dodge, -limit, limit)
		var middle: Vector3 = _lane_point(track, offset + reach * 0.5, lane, to_height)
		var end: Vector3 = _lane_point(track, offset + reach, lane, to_height)
		if _is_clear(world, start, middle, tuning.collision_radius) \
				and _is_clear(world, middle, end, tuning.collision_radius):
			return lane
	return wanted


static func _lane_point(track: TrackDefinition, offset: float, lane: float,
		height: float) -> Vector3:
	return track.point_at(offset) + track.side_at(offset) * lane + Vector3.UP * height


static func _is_clear(world: SimWorld, from: Vector3, to: Vector3, radius: float) -> bool:
	var hit: SimHit = world.sweep_sphere(from, to - from, radius)
	return not hit.hit or hit.normal.y >= VehicleMotion.FLOOR_NORMAL_Y
