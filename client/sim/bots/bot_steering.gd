class_name BotSteering
extends RefCounted
## Elección de carril y nivel: cápsulas, rivales, trampas y obstáculos
## fijos y sueltos.

## Las pistas no tienen barandas: margen hasta el borde de la calzada.
const WALL_MARGIN: float = 3.5
## Margen extra en los tramos por encima de esta altura.
const ELEVATED_HEIGHT: float = 2.0
const ELEVATED_MARGIN: float = 1.0
## Para esquivar un obstáculo en el piso se admite acercarse más al borde.
const DODGE_MARGIN: float = 2.0
const CAR_CLEARANCE: float = 2.4
const PLANE_CLEARANCE: float = 5.0
## La nave se abre al girar: pasa más lejos de los rivales que un auto.
const SHIP_CLEARANCE: float = 3.6
const HAZARD_MARGIN: float = 1.0
const CAR_SIGHT: float = 10.0
const CAR_SIGHT_PER_SPEED: float = 0.4
## Diferencia de altura a partir de la cual no estorba.
const CAR_LEVEL_GAP: float = 3.0
const PLANE_LEVEL_GAP: float = 2.5
## Pasos que se mantiene un nivel antes de cambiar por un rival o una cápsula.
const LEVEL_HOLD_TICKS: int = 90
## El barrido va algo elevado para que los cambios de pendiente no lo corten.
const PROBE_LIFT: float = 0.7
const PROBE_BACK: float = 2.0
## Los sueltos desde esta masa se esquivan; los livianos se llevan por delante.
const HEAVY_MASS: float = 0.4
## Margen a cada lado de un obstáculo suelto, además de su contorno.
const CAR_MARGIN: float = 1.4
const PLANE_MARGIN: float = 3.0
## Un avión pasa por encima si le sobra esta altura.
const OVERFLY_GAP: float = 1.5
## Alcance de lo que hace esquivar de costado a una nave.
const DASH_AHEAD: float = 14.0
const DASH_MISSILE_DISTANCE: float = 20.0
## Largo de la franja del costado que debe estar libre de rivales.
const DASH_BESIDE: float = 7.0
## Carriles que se prueban, relativos al deseado, cuando hay un obstáculo.
const DODGES: Array[float] = [0.0, 3.0, -3.0, 5.5, -5.5, 8.0, -8.0]


static func choose_line(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld) -> void:
	var difficulty: BotDifficulty = config.bot_difficulty
	var air: bool = vehicle.category == VehicleState.Category.AIR
	# Las naves también eligen nivel.
	var flying: bool = vehicle.category != VehicleState.Category.GROUND
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	var speed: float = vehicle.linear_velocity.length()
	var margin: float = WALL_MARGIN
	var dodge_margin: float = DODGE_MARGIN
	if track.point_at(vehicle.track_offset + speed * 0.5).y > ELEVATED_HEIGHT:
		margin += ELEVATED_MARGIN
		dodge_margin = margin
	var limit: float = maxf(0.0, track.half_width - margin)
	var dodge_limit: float = maxf(0.0, track.half_width - dodge_margin)
	if memory.level < 0:
		memory.level = vehicle.flight_level
	memory.level_ticks += difficulty.decision_interval_ticks
	var level: int = memory.level
	var wanted: float = memory.lane + memory.line_error
	var spot: CapsuleSpot = _capsule_ahead(vehicle, state, track, difficulty.sight_distance)
	if spot != null:
		var offset: float = track.closest_offset_near(spot.position,
				vehicle.track_offset + _ahead(track, vehicle, spot.position), 20.0)
		var relative: Vector3 = spot.position - track.point_at(offset)
		wanted = relative.dot(track.side_at(offset))
		if flying:
			level = _nearest_level(tuning, relative.y)
	wanted = clampf(wanted, -limit, limit)

	var own: float = (vehicle.position - track.point_at(vehicle.track_offset)) \
			.dot(track.side_at(vehicle.track_offset))
	var sight: float = CAR_SIGHT + speed * CAR_SIGHT_PER_SPEED
	var gap: float = PLANE_LEVEL_GAP if air else CAR_LEVEL_GAP
	var clearance: float = CAR_CLEARANCE
	if air:
		clearance = PLANE_CLEARANCE
	elif vehicle.category == VehicleState.Category.SPACE:
		clearance = SHIP_CLEARANCE
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		# Un rival justo delante en el mismo nivel se pasa por otro.
		if flying and other.flight_level == level and spot == null \
				and _blocks(vehicle, track, other.position, own, sight):
			level = _other_level(tuning, level)
			continue
		wanted = _avoid(vehicle, track, other.position, wanted, own,
				clearance, sight, gap, limit)
	for patch: HazardPatch in state.hazards:
		wanted = _avoid(vehicle, track, patch.position, wanted, own,
				config.powerups[patch.powerup].radius + HAZARD_MARGIN,
				difficulty.sight_distance, gap, limit)
	# Histéresis: no se cambia de nivel dos veces seguidas.
	if level != memory.level and memory.level_ticks < LEVEL_HOLD_TICKS:
		level = memory.level
	for movable: MovableState in state.movables:
		var loose: MovableSpot = track.movables[movable.id]
		if loose.def.mass < HEAVY_MASS or vehicle.position.distance_squared_to(movable.position) \
				> difficulty.sight_distance * difficulty.sight_distance:
			continue
		var half_height: float = loose.def.size.y * 0.5
		var footprint: float = loose.radius if loose.def.shape == MovableDef.Shape.SPHERE \
				else maxf(loose.def.size.x, loose.def.size.z) * 0.5
		if not air:
			# La nave pasa por encima de lo que queda bajo su casco.
			if vehicle.category == VehicleState.Category.SPACE \
					and movable.position.y + half_height < vehicle.position.y - tuning.body_radius:
				continue
			wanted = _avoid(vehicle, track, movable.position, wanted, own,
					footprint + CAR_MARGIN, difficulty.sight_distance,
					CAR_LEVEL_GAP + half_height, limit)
			continue
		# Si llega a la altura del nivel se pasa por el de arriba, sin histéresis.
		var top: float = movable.position.y + half_height \
				- track.point_at(vehicle.track_offset).y
		if top + OVERFLY_GAP > tuning.level_height(level) \
				and _ahead(track, vehicle, movable.position) > 0.5 \
				and level + 1 < tuning.flight_levels.size() \
				and absf(own + (movable.position - vehicle.position).dot(
						track.side_at(vehicle.track_offset)) - wanted) < footprint + PLANE_MARGIN:
			level += 1

	var height: float = tuning.level_height(level) if flying else 0.0
	var lane: float = _clear_lane(vehicle, track, world, tuning, wanted, dodge_limit, height)
	if is_nan(lane) and flying:
		# Obstáculo en todos los carriles de este nivel: se prueban los otros.
		for other_level: int in tuning.flight_levels.size():
			if other_level == level:
				continue
			lane = _clear_lane(vehicle, track, world, tuning, wanted, dodge_limit,
					tuning.level_height(other_level))
			if not is_nan(lane):
				level = other_level
				break
	if flying and level != memory.level:
		memory.level = level
		memory.level_ticks = 0
	memory.lateral = wanted if is_nan(lane) else lane


static func _nearest_level(tuning: VehicleTuning, height: float) -> int:
	var best: int = 0
	for level: int in tuning.flight_levels.size():
		if absf(tuning.level_height(level) - height) < absf(tuning.level_height(best) - height):
			best = level
	return best


# El nivel de arriba; desde el más alto, el de abajo.
static func _other_level(tuning: VehicleTuning, level: int) -> int:
	return level + 1 if level + 1 < tuning.flight_levels.size() else level - 1


static func _blocks(vehicle: VehicleState, track: TrackDefinition, obstacle: Vector3,
		own: float, sight: float) -> bool:
	var to_obstacle: Vector3 = obstacle - vehicle.position
	if to_obstacle.length_squared() > sight * sight or absf(to_obstacle.y) > PLANE_LEVEL_GAP:
		return false
	var side: float = own + to_obstacle.dot(track.side_at(vehicle.track_offset))
	return _ahead(track, vehicle, obstacle) > 0.5 and absf(side - own) < PLANE_CLEARANCE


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
		# Autos: solo las del suelo; aviones: solo las del aire; naves: todas.
		if spot.airborne and vehicle.category == VehicleState.Category.GROUND \
				or not spot.airborne and vehicle.category == VehicleState.Category.AIR:
			continue
		if spot.off_road or state.capsule_ticks[index] > 0 \
				or not (damaged if spot.type == CapsuleSpot.Type.REPAIR else room):
			continue
		var to_spot: Vector3 = spot.position - vehicle.position
		if to_spot.length_squared() > sight * sight:
			continue
		var forward: float = _ahead(track, vehicle, spot.position)
		# Fuera de alcance: detrás, de lado o en otro nivel.
		var reach_height: float = 12.0 if vehicle.category != VehicleState.Category.GROUND \
				else CAR_LEVEL_GAP
		if forward < 8.0 or absf(to_spot.y) > reach_height or to_spot.length() > forward * 1.4:
			continue
		var cost: float = to_spot.length()
		if cost < best_cost:
			best_cost = cost
			best = spot
	return best


static func _avoid(vehicle: VehicleState, track: TrackDefinition, obstacle: Vector3,
		wanted: float, own: float, clearance: float, sight: float, gap: float,
		limit: float) -> float:
	var to_obstacle: Vector3 = obstacle - vehicle.position
	if to_obstacle.length_squared() > sight * sight or absf(to_obstacle.y) > gap:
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


# NAN si ningún carril está libre a esa altura.
static func _clear_lane(vehicle: VehicleState, track: TrackDefinition, world: SimWorld,
		tuning: VehicleTuning, wanted: float, limit: float, height: float) -> float:
	var reach: float = 12.0 + vehicle.linear_velocity.length() * 0.6
	var offset: float = vehicle.track_offset
	var relative: Vector3 = vehicle.position - track.point_at(offset)
	var own: float = relative.dot(track.side_at(offset))
	# La nave flota lejos del piso: no necesita elevar el barrido.
	var ship: bool = vehicle.category == VehicleState.Category.SPACE
	var probe_lift: float = 0.0 if ship else PROBE_LIFT
	var from_height: float = relative.y + probe_lift
	var to_height: float = (relative.y if vehicle.category == VehicleState.Category.GROUND
			else height) + probe_lift
	# Se sale desde atrás: el barrido ignora lo que ya está tocando.
	var start: Vector3 = _lane_point(track, offset - PROBE_BACK, own, from_height)
	for dodge: float in DODGES:
		var lane: float = clampf(wanted + dodge, -limit, limit)
		var middle: Vector3 = _lane_point(track, offset + reach * 0.5, lane, to_height)
		var end: Vector3 = _lane_point(track, offset + reach, lane, to_height)
		if _is_clear(world, start, middle, tuning.collision_radius) \
				and _is_clear(world, middle, end, tuning.collision_radius):
			return lane
	return NAN


static func _lane_point(track: TrackDefinition, offset: float, lane: float,
		height: float) -> Vector3:
	return track.point_at(offset) + track.side_at(offset) * lane + Vector3.UP * height


static func _is_clear(world: SimWorld, from: Vector3, to: Vector3, radius: float) -> bool:
	var hit: SimHit = world.sweep_sphere(from, to - from, radius)
	return not hit.hit or hit.normal.y >= VehicleMotion.FLOOR_NORMAL_Y


## Esquiva lateral de la nave ante un misil cercano o algo justo delante: el lado (1,
## derecha) o 0 si no hace falta o se saldría de la calzada.
static func dash_side(vehicle: VehicleState, state: RaceState, config: RaceConfig,
		track: TrackDefinition, world: SimWorld) -> int:
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	if vehicle.dash_ticks != 0 or vehicle.drift_ticks != 0 or not vehicle.is_active():
		return 0
	var side: Vector3 = track.side_at(vehicle.track_offset)
	var own: float = (vehicle.position - track.point_at(vehicle.track_offset)).dot(side)
	# Desde qué lado llega el peligro, visto desde la nave.
	var danger: float = NAN
	for missile: MissileState in state.missiles:
		if missile.owner_id != vehicle.id and missile.target_id == vehicle.id \
				and missile.position.distance_to(vehicle.position) < DASH_MISSILE_DISTANCE:
			danger = (missile.position - vehicle.position).dot(side)
	var ahead: Array[Vector3] = []
	for other: VehicleState in state.vehicles:
		if other.id != vehicle.id and other.is_active():
			ahead.append(other.position)
	for movable: MovableState in state.movables:
		if track.movables[movable.id].def.mass >= HEAVY_MASS:
			ahead.append(movable.position)
	for point: Vector3 in ahead:
		var to_point: Vector3 = point - vehicle.position
		var forward: float = _ahead(track, vehicle, point)
		if forward > 1.0 and forward < DASH_AHEAD and absf(to_point.y) < CAR_LEVEL_GAP \
				and absf(to_point.dot(side)) < CAR_CLEARANCE:
			danger = to_point.dot(side)
	if is_nan(danger):
		return 0
	var reach: float = tuning.dash_speed / maxf(tuning.glide_damping, 0.1)
	var limit: float = maxf(0.0, track.half_width - DODGE_MARGIN)
	var first: int = -1 if danger > 0.0 else 1
	for way: int in [first, -first]:
		if absf(own + way * reach) <= limit and not _rival_beside(vehicle, state, side * way,
				reach) and _is_clear(world, vehicle.position,
				vehicle.position + side * (way * reach), tuning.collision_radius):
			return way
	return 0


# Si hay alguien a la par hacia ese lado: la esquiva terminaría en choque.
static func _rival_beside(vehicle: VehicleState, state: RaceState, way: Vector3,
		reach: float) -> bool:
	for other: VehicleState in state.vehicles:
		if other.id == vehicle.id or not other.is_active():
			continue
		var relative: Vector3 = other.position - vehicle.position
		var beside: float = relative.dot(way)
		if absf(relative.y) < CAR_LEVEL_GAP and beside > 0.0 and beside < reach + SHIP_CLEARANCE \
				and (relative - way * beside).length() < DASH_BESIDE:
			return true
	return false
