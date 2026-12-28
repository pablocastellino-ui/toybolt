class_name PathFollower
extends RefCounted
## Conduce siguiendo la curva central: anticipa y frena antes de las curvas.

const CURVE_WINDOW: float = 20.0
## Puntos, delante del vehículo, donde empieza cada ventana de curva revisada.
const BRAKE_PROBES: int = 9
const BRAKE_SPACING: float = 15.0


## La nave derrapa: corrige el volante con la marcha y frena antes.
const SHIP_SLIP: float = 0.5
const SHIP_BRAKE_LEAD: float = 6.0


## lateral desplaza la trazada respecto de la curva; level es el nivel de vuelo buscado (< 0: el actual).
static func drive(state: VehicleState, tuning: VehicleTuning, stats: VehicleStats,
		track: TrackDefinition, lateral: float = 0.0, level: int = -1) -> VehicleInput:
	var input := VehicleInput.new()
	var basis := Basis(state.rotation)
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var speed: float = Vector2(state.linear_velocity.x, state.linear_velocity.z).length()
	var offset: float = track.closest_offset_near(state.position, state.track_offset)
	var ship: bool = state.category == VehicleState.Category.SPACE
	var heading: Vector3 = forward
	if ship and speed > 10.0:
		var course := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z) / speed
		if course.dot(forward) > 0.5:
			heading = forward.lerp(course, SHIP_SLIP).normalized()

	var look: float = 8.0 + speed * 0.22
	var target: Vector3 = track.point_at(offset + look) \
			+ track.side_at(offset + look) * lateral
	var to_target := Vector3(target.x - state.position.x, 0.0, target.z - state.position.z)
	var angle: float = heading.signed_angle_to(to_target.normalized(), Vector3.UP)
	input.steer = clampf(-angle * 3.0, -1.0, 1.0)

	var wanted: float = tuning.max_speed_for(stats)
	var turn_rate: float = tuning.turn_rate_for(stats)
	for probe: int in BRAKE_PROBES:
		var start: float = probe * BRAKE_SPACING
		var bend: float = _flat_angle(track.direction_at(offset + start),
				track.direction_at(offset + start + CURVE_WINDOW))
		if bend < 0.05:
			continue
		var corner: float = turn_rate * (CURVE_WINDOW / bend) * 0.75
		# Se puede llegar más rápido cuanto más lejos esté la curva.
		if ship:
			start = maxf(0.0, start - SHIP_BRAKE_LEAD)
		wanted = minf(wanted, sqrt(corner * corner + tuning.brake_deceleration * start))
	if speed < wanted:
		input.throttle = 1.0
	elif speed > wanted + 4.0:
		input.brake = 1.0

	# Una pulsación por nivel: tras pedir uno hay que soltar un paso.
	if state.category != VehicleState.Category.GROUND and level >= 0 and state.pitch_held == 0:
		input.pitch = signf(level - state.flight_level)
	return input


static func _flat_angle(from: Vector3, to: Vector3) -> float:
	return absf(Vector2(from.x, from.z).angle_to(Vector2(to.x, to.z)))
