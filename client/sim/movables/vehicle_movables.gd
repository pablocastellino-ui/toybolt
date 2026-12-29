class_name VehicleMovables
extends RefCounted
## Choque de un vehículo de la carrera con los obstáculos: lo usan el servidor y la
## predicción del cliente. No causa daño.

## Velocidad de cierre a partir de la cual se avisa el choque.
const EVENT_SPEED: float = 6.0
## Pasos entre avisos del mismo vehículo contra el mismo obstáculo.
const EVENT_GAP: int = 15


## El auto es la cápsula de su cuerpo; el avión suma la del ala.
static func shape(vehicle: VehicleState, config: RaceConfig) -> MovableVehicle:
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	var result := MovableVehicle.new()
	var axis: Vector3 = VehicleCollisions.body_axis(vehicle, tuning)
	var center: Vector3 = vehicle.position + VehicleMotion.lift(vehicle, tuning.body_radius)
	result.add_capsule(center - axis, center + axis, tuning.body_radius * vehicle.size())
	var wing: PackedVector3Array = VehicleCollisions.wing_segment(vehicle, tuning,
			vehicle.position)
	if not wing.is_empty():
		result.add_capsule(wing[0], wing[1], tuning.wing_radius * vehicle.size())
	result.mass = VehicleCollisions.mass_of(vehicle, config)
	result.velocity = vehicle.linear_velocity
	result.motion = vehicle.linear_velocity * SimClock.TICK_DELTA
	return result


## Aplica el efecto al vehículo y a los obstáculos de la lista.
static func collide(vehicle: VehicleState, movables: Array[MovableState],
		spots: Array[MovableSpot], config: RaceConfig, world: SimWorld) -> MovableImpact:
	var impact: MovableImpact = Movables.collide_vehicle(movables, spots,
			shape(vehicle, config), world, SimClock.TICK_DELTA)
	if vehicle.category == VehicleState.Category.AIR:
		vehicle.knock_velocity += impact.velocity_change
		var ahead: Vector3 = -Basis(vehicle.rotation).z
		vehicle.cruise_speed = maxf(0.0,
				vehicle.cruise_speed + minf(0.0, impact.velocity_change.dot(ahead)))
	else:
		vehicle.linear_velocity += impact.velocity_change
	if impact.position_correction != Vector3.ZERO:
		VehicleMotion.move(vehicle, impact.position_correction,
				config.tuning_for(vehicle.category), world)
	return impact


## El aviso del choque, o null si es leve o muy seguido del anterior.
static func event(state: RaceState, vehicle: VehicleState,
		impact: MovableImpact) -> RaceEvent:
	if impact.closing_speed < EVENT_SPEED:
		return null
	var key: int = vehicle.id * 1024 + impact.movable_id
	if state.movable_hits.has(key) and state.tick - state.movable_hits[key] < EVENT_GAP:
		return null
	state.movable_hits[key] = state.tick
	return RaceEvent.new(state.tick, RaceEvent.Type.MOVABLE_HIT, vehicle.id, impact.point,
			roundi(impact.closing_speed), impact.movable_id)
