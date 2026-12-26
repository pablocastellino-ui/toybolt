class_name AirProfile
extends RefCounted
## Perfil aéreo asistido: avance continuo, giro con alabeo y corredor de vuelo.


static func step(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition, dt: float) -> void:
	if Respawn.update(state, input, tuning, stats, world, track):
		return

	var angles: Vector3 = Basis(state.rotation).get_euler()
	var pitch: float = angles.x
	var yaw: float = angles.y
	var roll: float = angles.z

	_update_cruise(state, input, tuning, stats, dt)

	var yaw_rate: float = lerpf(state.angular_velocity.y,
			-input.steer * tuning.turn_rate_for(stats), minf(1.0, tuning.yaw_response * dt))
	yaw += yaw_rate * dt
	roll = lerpf(roll, -input.steer * deg_to_rad(tuning.bank_degrees),
			minf(1.0, tuning.bank_response * dt))
	var max_pitch: float = deg_to_rad(tuning.max_pitch_degrees)
	var pitch_target: float = input.pitch * max_pitch

	# Límites suaves: cuánto se penetró en cada franja del borde (0 a 1).
	var offset: float = track.closest_offset_near(state.position, state.track_offset)
	var center: Vector3 = track.point_at(offset)
	var along: Vector3 = track.direction_at(offset)
	var side: Vector3 = along.cross(Vector3.UP).normalized()
	var lateral: float = (state.position - center).dot(side)
	var height: float = state.position.y - center.y
	var margin: float = tuning.corridor_soft_margin
	var high: float = clampf(
			(height - (track.corridor_max_height - margin)) / margin, 0.0, 1.0)
	var low: float = clampf(
			(track.corridor_min_height + margin - height) / margin, 0.0, 1.0)
	var outward: float = clampf(
			(absf(lateral) - (track.corridor_half_width - margin)) / margin, 0.0, 1.0)
	if high > 0.0:
		pitch_target = minf(pitch_target, lerpf(max_pitch, -max_pitch * 0.25, high))
	if low > 0.0:
		pitch_target = maxf(pitch_target, lerpf(-max_pitch, max_pitch * 0.25, low))
	pitch = move_toward(pitch, pitch_target, deg_to_rad(tuning.pitch_rate_degrees) * dt)
	pitch = clampf(pitch, -max_pitch, max_pitch)

	var forward: Vector3 = -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z
	if outward > 0.0 and forward.dot(side * signf(lateral)) > 0.0:
		var tangent: Vector3 = along if forward.dot(along) >= 0.0 else -along
		yaw = _turn_toward(yaw, forward, tangent,
				tuning.corridor_steer_rate * outward * dt)
		forward = -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z

	var velocity: Vector3 = forward * state.cruise_speed
	velocity -= side * (signf(lateral) * outward * tuning.corridor_push)
	velocity.y += (low - high) * tuning.corridor_push
	velocity += state.knock_velocity
	state.knock_velocity *= exp(-tuning.knock_decay * dt)
	if state.knock_velocity.length_squared() < 0.01:
		state.knock_velocity = Vector3.ZERO

	var start: Vector3 = state.position
	var target: Vector3 = _clamp_to_corridor(start + velocity * dt, state.track_offset, track)
	state.linear_velocity = velocity
	var wall: SimHit = VehicleMotion.move(
			state, target - start, tuning.collision_radius, world)
	state.position = _clamp_to_corridor(state.position, state.track_offset, track)
	if wall != null:
		var away := Vector3(wall.normal.x, 0.0, wall.normal.z)
		if away.length_squared() > 0.01 and forward.dot(away) < 0.0:
			away = away.normalized()
			var tangent: Vector3 = forward - away * forward.dot(away)
			tangent.y = 0.0
			# De frente contra una columna se elige siempre el mismo lado.
			if tangent.length() < 0.3:
				tangent = away.cross(Vector3.UP)
			yaw = _turn_toward(yaw, forward, tangent.normalized() + away * 0.3,
					tuning.obstacle_deflect_rate * dt)

	# La rapidez se conserva: el corredor y los choques solo cambian la dirección.
	var travel: Vector3 = state.position - start
	var direction: Vector3 = travel.normalized() if travel.length_squared() > 0.0001 else forward
	state.linear_velocity = direction * state.cruise_speed
	state.angular_velocity = Vector3(0.0, yaw_rate, 0.0)
	state.rotation = Basis.from_euler(Vector3(pitch, yaw, roll)) \
			.get_rotation_quaternion().normalized()
	state.grounded = false
	if state.turbo_ticks > 0:
		state.turbo_ticks -= 1


# La velocidad vuelve de forma gradual tras un golpe o un turbo, sin saltos.
static func _update_cruise(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, dt: float) -> void:
	var factor: float = state.slow_factor if state.slow_ticks > 0 else 1.0
	var minimum: float = tuning.min_speed_for(stats) * factor
	var maximum: float = tuning.max_speed_for(stats) * factor
	var cruise: float = state.cruise_speed
	cruise += tuning.acceleration_for(stats) * 0.5 * input.throttle * dt
	cruise -= tuning.brake_deceleration * 0.4 * input.brake * dt
	if state.turbo_ticks > 0:
		maximum *= tuning.turbo_speed_factor
		cruise = maxf(cruise, minf(maximum, cruise + tuning.turbo_acceleration * dt))
	if cruise > maximum:
		cruise = maxf(maximum, minf(cruise, state.cruise_speed)
				- tuning.overspeed_deceleration * dt)
	elif cruise < minimum:
		cruise = minf(minimum, maxf(cruise, state.cruise_speed)
				+ tuning.acceleration_for(stats) * dt)
	state.cruise_speed = cruise


static func _turn_toward(yaw: float, forward: Vector3, target: Vector3, max_angle: float) -> float:
	var from := Vector2(forward.x, forward.z)
	var to := Vector2(target.x, target.z)
	# En el plano XZ el ángulo de Vector2 es opuesto al giro sobre +Y.
	return yaw + clampf(-from.angle_to(to), -max_angle, max_angle)


static func _clamp_to_corridor(position: Vector3, hint: float,
		track: TrackDefinition) -> Vector3:
	var offset: float = track.closest_offset_near(position, hint)
	var center: Vector3 = track.point_at(offset)
	var side: Vector3 = track.side_at(offset)
	var lateral: float = (position - center).dot(side)
	var limited: float = clampf(lateral, -track.corridor_half_width, track.corridor_half_width)
	position += side * (limited - lateral)
	position.y = clampf(position.y, center.y + track.corridor_min_height,
			center.y + track.corridor_max_height)
	return position
