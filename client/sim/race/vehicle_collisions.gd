class_name VehicleCollisions
extends RefCounted
## Choques entre vehículos: separación e impulso propios según el peso.

## Velocidad de cierre a partir de la cual se avisa el choque.
const EVENT_SPEED: float = 4.0


## Todo se calcula sobre el estado previo y se aplica al final: el orden no influye.
static func resolve(state: RaceState, config: RaceConfig, world: SimWorld,
		events: Array[RaceEvent]) -> void:
	var count: int = state.vehicles.size()
	var shifts := PackedVector3Array()
	var impulses := PackedVector3Array()
	var axes := PackedVector3Array()
	shifts.resize(count)
	impulses.resize(count)
	for vehicle: VehicleState in state.vehicles:
		axes.append(-Basis(vehicle.rotation).z
				* config.tuning_for(vehicle.category).body_half_length)
	for i: int in count:
		var a: VehicleState = state.vehicles[i]
		if not a.is_active():
			continue
		for j: int in range(i + 1, count):
			var b: VehicleState = state.vehicles[j]
			if not b.is_active() or a.position.distance_squared_to(b.position) > 16.0:
				continue
			_pair(state, config, a, b, axes[i], axes[j], shifts, impulses, events)
	for i: int in count:
		if shifts[i] != Vector3.ZERO or impulses[i] != Vector3.ZERO:
			_apply(state.vehicles[i], config, world, shifts[i], impulses[i])


static func _pair(state: RaceState, config: RaceConfig, a: VehicleState, b: VehicleState,
		axis_a: Vector3, axis_b: Vector3, shifts: PackedVector3Array,
		impulses: PackedVector3Array, events: Array[RaceEvent]) -> void:
	var tuning_a: VehicleTuning = config.tuning_for(a.category)
	var tuning_b: VehicleTuning = config.tuning_for(b.category)
	var reach: float = tuning_a.body_radius + tuning_b.body_radius
	var depth: float = 0.0
	var away := Vector3.ZERO
	for end_a: float in [-1.0, 1.0]:
		for end_b: float in [-1.0, 1.0]:
			var between: Vector3 = (a.position + axis_a * end_a) - (b.position + axis_b * end_b)
			var overlap: float = reach - between.length()
			if overlap > depth:
				depth = overlap
				away = between
	if depth <= 0.0:
		return
	# Entre autos el empuje es horizontal para que ninguno trepe al otro.
	if a.category == VehicleState.Category.GROUND and b.category == VehicleState.Category.GROUND:
		away.y = 0.0
	if away.length_squared() < 0.000001:
		away = a.position - b.position
		if away.length_squared() < 0.000001:
			away = Basis(a.rotation).x
	var normal: Vector3 = away.normalized()
	var mass_a: float = tuning_a.mass_for(config.participants[a.id].stats)
	var mass_b: float = tuning_b.mass_for(config.participants[b.id].stats)
	var share_a: float = mass_b / (mass_a + mass_b)
	shifts[a.id] += normal * depth * share_a
	shifts[b.id] -= normal * depth * (1.0 - share_a)
	var closing: float = -(a.linear_velocity - b.linear_velocity).dot(normal)
	if closing <= 0.0:
		return
	var change: float = (1.0 + tuning_a.restitution) * closing
	impulses[a.id] += normal * minf(tuning_a.max_impulse, change * share_a)
	impulses[b.id] -= normal * minf(tuning_b.max_impulse, change * (1.0 - share_a))
	if closing >= EVENT_SPEED:
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.COLLISION, a.id,
				(a.position + b.position) * 0.5, roundi(closing), b.id))


static func _apply(vehicle: VehicleState, config: RaceConfig, world: SimWorld,
		shift: Vector3, impulse: Vector3) -> void:
	if vehicle.category == VehicleState.Category.AIR:
		vehicle.knock_velocity += impulse
	else:
		vehicle.linear_velocity += impulse
	# El movimiento barre la geometría: la separación no puede meterlo en un muro.
	VehicleMotion.move(vehicle, shift, config.tuning_for(vehicle.category).collision_radius,
			world)
