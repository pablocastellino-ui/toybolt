class_name PathFollower
extends RefCounted
## Conduce siguiendo la curva central: anticipa y frena antes de las curvas.

const CURVE_WINDOW: float = 14.0


## lateral desplaza la trazada respecto de la curva; height es la altura de vuelo (< 0: la normal).
static func drive(state: VehicleState, tuning: VehicleTuning, stats: VehicleStats,
		track: TrackDefinition, lateral: float = 0.0, height: float = -1.0) -> VehicleInput:
	var input := VehicleInput.new()
	var basis := Basis(state.rotation)
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var speed: float = Vector2(state.linear_velocity.x, state.linear_velocity.z).length()
	var offset: float = track.closest_offset_near(state.position, state.track_offset)

	var look: float = 6.0 + speed * 0.3
	var target: Vector3 = track.point_at(offset + look) \
			+ track.side_at(offset + look) * lateral
	var to_target := Vector3(target.x - state.position.x, 0.0, target.z - state.position.z)
	var angle: float = forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	input.steer = clampf(-angle * 3.0, -1.0, 1.0)

	var wanted: float = tuning.max_speed_for(stats)
	var turn_rate: float = tuning.turn_rate_for(stats)
	for start: float in [0.0, 10.0, 20.0, 30.0]:
		var bend: float = _flat_angle(track.direction_at(offset + start),
				track.direction_at(offset + start + CURVE_WINDOW))
		if bend < 0.05:
			continue
		var corner: float = turn_rate * (CURVE_WINDOW / bend) * 0.75
		# Se puede llegar más rápido cuanto más lejos esté la curva.
		wanted = minf(wanted, sqrt(corner * corner + tuning.brake_deceleration * start))
	if speed < wanted:
		input.throttle = 1.0
	elif speed > wanted + 2.0:
		input.brake = 1.0

	if state.category == VehicleState.Category.AIR:
		var climb: float = target.y + (height if height >= 0.0 else tuning.flight_height) \
				- state.position.y
		input.pitch = clampf(
				atan2(climb, look * 0.6) / deg_to_rad(tuning.max_pitch_degrees), -1.0, 1.0)
	return input


static func _flat_angle(from: Vector3, to: Vector3) -> float:
	return absf(Vector2(from.x, from.z).angle_to(Vector2(to.x, to.z)))
