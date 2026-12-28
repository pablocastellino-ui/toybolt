class_name VehicleCollisions
extends RefCounted
## Choques entre vehículos: separación e impulso propios según el peso. El avión
## suma al cuerpo una cápsula a lo largo de las alas, que gira con el alabeo.

## Velocidad de cierre a partir de la cual se avisa el choque.
const EVENT_SPEED: float = 4.0
## Con un avance relativo mayor por paso se muestrea el recorrido para no atravesarse.
const SWEEP_STEP: float = 0.8
## Aviones con menos diferencia de altura que esta se consideran del mismo nivel.
const LEVEL_GAP: float = 2.0
## Giro del rumbo por cada u/s de cierre en un golpe de ala (rad).
const WING_YAW_PER_SPEED: float = 0.004
## Más lejos que esto dos vehículos no pueden tocarse en un paso, ni gigantes ni con turbo.
const FAR: float = 20.0
## Cuánto pesa de más un gigante.
const GIANT_MASS: float = 4.0


## Contacto más profundo entre dos vehículos.
class Contact:
	var depth: float = 0.0
	## Del segundo hacia el primero.
	var away: Vector3 = Vector3.ZERO
	var point: Vector3 = Vector3.ZERO


## Todo se calcula sobre el estado previo y se aplica al final: el orden no influye.
## El daño (RF-87) solo se aplica con damage_track: la predicción del cliente no lo pasa.
static func resolve(state: RaceState, config: RaceConfig, world: SimWorld,
		events: Array[RaceEvent], damage_track: TrackDefinition = null) -> void:
	var count: int = state.vehicles.size()
	var shifts := PackedVector3Array()
	var impulses := PackedVector3Array()
	var turns := PackedFloat32Array()
	var damages := PackedInt32Array()
	var sources := PackedInt32Array()
	var points := PackedVector3Array()
	shifts.resize(count)
	impulses.resize(count)
	turns.resize(count)
	damages.resize(count)
	sources.resize(count)
	points.resize(count)
	for i: int in count:
		var a: VehicleState = state.vehicles[i]
		if not a.is_active():
			continue
		for j: int in range(i + 1, count):
			var b: VehicleState = state.vehicles[j]
			if a.position.distance_squared_to(b.position) > FAR * FAR:
				continue
			if not b.is_active() or not near(a, b, config):
				continue
			var found: Contact = _sweep(a, b, config)
			if found == null:
				continue
			var tuning_a: VehicleTuning = config.tuning_for(a.category)
			var tuning_b: VehicleTuning = config.tuning_for(b.category)
			var normal: Vector3 = _normal(a, b, found.away)
			var mass_a: float = mass_of(a, config)
			var mass_b: float = mass_of(b, config)
			var share_a: float = mass_b / (mass_a + mass_b)
			shifts[a.id] += normal * found.depth * share_a
			shifts[b.id] -= normal * found.depth * (1.0 - share_a)
			var closing: float = -(a.linear_velocity - b.linear_velocity).dot(normal)
			if closing <= 0.0:
				continue
			var change: float = (1.0 + tuning_a.restitution) * closing
			impulses[a.id] += normal * minf(tuning_a.max_impulse, change * share_a)
			impulses[b.id] -= normal * minf(tuning_b.max_impulse, change * (1.0 - share_a))
			if closing < EVENT_SPEED:
				continue
			turns[a.id] += _wing_turn(a, tuning_a, found.point, closing)
			turns[b.id] += _wing_turn(b, tuning_b, found.point, closing)
			events.append(RaceEvent.new(state.tick, RaceEvent.Type.COLLISION, a.id,
					(a.position + b.position) * 0.5, roundi(closing), b.id))
			# De varios golpes en un paso, a cada uno le cuenta el más fuerte.
			for hit: Array in [[a.id, b.id, share_a], [b.id, a.id, 1.0 - share_a]]:
				var damage: int = Damage.bump_damage(closing, hit[2])
				if damage > damages[hit[0]]:
					damages[hit[0]] = damage
					sources[hit[0]] = hit[1]
					points[hit[0]] = found.point
	for i: int in count:
		var vehicle: VehicleState = state.vehicles[i]
		if shifts[i] != Vector3.ZERO or impulses[i] != Vector3.ZERO:
			_apply(vehicle, config, world, shifts[i], impulses[i])
		if turns[i] != 0.0:
			var limit: float = config.tuning_for(vehicle.category).wing_yaw_limit
			vehicle.rotation = (Quaternion(Vector3.UP, clampf(turns[i], -limit, limit))
					* vehicle.rotation).normalized()
	if damage_track == null:
		return
	for i: int in count:
		if damages[i] > 0:
			Damage.apply_bump(state, damage_track, state.vehicles[i], damages[i], sources[i],
					points[i], events)


## Si pueden haberse tocado en este paso.
static func near(a: VehicleState, b: VehicleState, config: RaceConfig) -> bool:
	var reach: float = _extent(config.tuning_for(a.category)) * a.size() \
			+ _extent(config.tuning_for(b.category)) * b.size() \
			+ (a.linear_velocity - b.linear_velocity).length() * SimClock.TICK_DELTA
	return a.position.distance_squared_to(b.position) <= reach * reach


static func mass_of(vehicle: VehicleState, config: RaceConfig) -> float:
	var own: float = config.tuning_for(vehicle.category) \
			.mass_for(config.participants[vehicle.id].stats)
	return own * GIANT_MASS if vehicle.giant_ticks > 0 else own


# Distancia máxima del centro a cualquier punto del volumen.
static func _extent(tuning: VehicleTuning) -> float:
	var body: float = tuning.body_half_length + tuning.body_radius
	if tuning.wing_half_span <= 0.0:
		return body
	return maxf(body, tuning.wing_half_span + tuning.wing_offset.length())


# Primer contacto del recorrido relativo del paso; null si no se tocan. La
# profundidad incluye lo que se avanzó después, para volver al lado de partida.
static func _sweep(a: VehicleState, b: VehicleState, config: RaceConfig) -> Contact:
	var motion: Vector3 = (a.linear_velocity - b.linear_velocity) * SimClock.TICK_DELTA
	var samples: int = ceili(motion.length() / SWEEP_STEP) if motion.length() > SWEEP_STEP else 0
	for index: int in samples + 1:
		var left: float = 1.0 - float(index) / samples if samples > 0 else 0.0
		var rest: Vector3 = motion * left
		var found: Contact = _contact(a, b, config, -rest)
		if found != null:
			found.depth += maxf(0.0, -rest.dot(_normal(a, b, found.away)))
			return found
	return null


# offset desplaza al primero respecto de su posición actual.
static func _contact(a: VehicleState, b: VehicleState, config: RaceConfig,
		offset: Vector3) -> Contact:
	var tuning_a: VehicleTuning = config.tuning_for(a.category)
	var tuning_b: VehicleTuning = config.tuning_for(b.category)
	var at_a: Vector3 = a.position + offset
	var axis_a: Vector3 = body_axis(a, tuning_a)
	var axis_b: Vector3 = body_axis(b, tuning_b)
	var size_a: float = a.size()
	var size_b: float = b.size()
	var best := Contact.new()
	for end_a: float in [-1.0, 1.0]:
		for end_b: float in [-1.0, 1.0]:
			_consider(best, at_a + axis_a * end_a, b.position + axis_b * end_b,
					tuning_a.body_radius * size_a, tuning_b.body_radius * size_b)
	var wing_a: PackedVector3Array = wing_segment(a, tuning_a, at_a)
	var wing_b: PackedVector3Array = wing_segment(b, tuning_b, b.position)
	if not wing_a.is_empty():
		_segments(best, wing_a[0], wing_a[1], b.position - axis_b, b.position + axis_b,
				tuning_a.wing_radius * size_a, tuning_b.body_radius * size_b)
	if not wing_b.is_empty():
		_segments(best, at_a - axis_a, at_a + axis_a, wing_b[0], wing_b[1],
				tuning_a.body_radius * size_a, tuning_b.wing_radius * size_b)
	if not wing_a.is_empty() and not wing_b.is_empty():
		_segments(best, wing_a[0], wing_a[1], wing_b[0], wing_b[1],
				tuning_a.wing_radius * size_a, tuning_b.wing_radius * size_b)
	if best.depth <= 0.0:
		return null
	# En el mismo nivel los aviones se apartan de costado: un ala sobre el fuselaje
	# ajeno empujaría en vertical y el control de altura los volvería a juntar.
	if a.category == VehicleState.Category.AIR and b.category == VehicleState.Category.AIR \
			and absf(at_a.y - b.position.y) < LEVEL_GAP:
		var apart := Vector3(at_a.x - b.position.x, 0.0, at_a.z - b.position.z)
		if apart.length_squared() > 0.000001:
			best.away = apart
	return best


## Del centro al extremo delantero del eje del cuerpo.
static func body_axis(vehicle: VehicleState, tuning: VehicleTuning) -> Vector3:
	return -Basis(vehicle.rotation).z * (tuning.body_half_length * vehicle.size())


## Extremos del eje de la cápsula del ala; vacío si no tiene alas.
static func wing_segment(vehicle: VehicleState, tuning: VehicleTuning,
		at: Vector3) -> PackedVector3Array:
	if tuning.wing_half_span <= 0.0:
		return PackedVector3Array()
	var basis := Basis(vehicle.rotation)
	var size: float = vehicle.size()
	var root: Vector3 = at + basis * tuning.wing_offset * size
	var span: Vector3 = basis.x * ((tuning.wing_half_span - tuning.wing_radius) * size)
	return PackedVector3Array([root - span, root + span])


static func _segments(best: Contact, from_a: Vector3, to_a: Vector3, from_b: Vector3,
		to_b: Vector3, radius_a: float, radius_b: float) -> void:
	var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
			from_a, to_a, from_b, to_b)
	_consider(best, closest[0], closest[1], radius_a, radius_b)


static func _consider(best: Contact, point_a: Vector3, point_b: Vector3, radius_a: float,
		radius_b: float) -> void:
	var between: Vector3 = point_a - point_b
	var overlap: float = radius_a + radius_b - between.length()
	if overlap > best.depth:
		best.depth = overlap
		best.away = between
		best.point = point_b + between * (radius_b / (radius_a + radius_b))


static func _normal(a: VehicleState, b: VehicleState, away: Vector3) -> Vector3:
	# Entre autos o naves el empuje es horizontal para que ninguno trepe al otro.
	if a.category != VehicleState.Category.AIR and b.category != VehicleState.Category.AIR:
		away.y = 0.0
	if away.length_squared() < 0.000001:
		away = a.position - b.position
		if away.length_squared() < 0.000001:
			away = Basis(a.rotation).x
	return away.normalized()


# Un golpe en el ala desvía el rumbo alejándose del otro.
static func _wing_turn(vehicle: VehicleState, tuning: VehicleTuning, point: Vector3,
		closing: float) -> float:
	if tuning.wing_half_span <= 0.0:
		return 0.0
	var side: float = (point - vehicle.position).dot(Basis(vehicle.rotation).x)
	if absf(side) <= tuning.body_radius * vehicle.size():
		return 0.0
	return signf(side) * closing * WING_YAW_PER_SPEED


static func _apply(vehicle: VehicleState, config: RaceConfig, world: SimWorld,
		shift: Vector3, impulse: Vector3) -> void:
	if vehicle.category == VehicleState.Category.AIR:
		vehicle.knock_velocity += impulse
	else:
		vehicle.linear_velocity += impulse
	# El movimiento barre la geometría: la separación no puede meterlo en un muro.
	VehicleMotion.move(vehicle, shift, config.tuning_for(vehicle.category), world)
