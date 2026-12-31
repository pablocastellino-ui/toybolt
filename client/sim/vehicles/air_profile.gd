class_name AirProfile
extends RefCounted
## Perfil aéreo asistido: avance continuo, giro con alabeo, altura libre y corredor.

## Zona muerta del mando de altura.
const PITCH_DEADZONE: float = 0.15
## Lo que la altura buscada puede adelantarse a la real mientras se sube o se baja: un
## obstáculo no la deja cargada.
const HEIGHT_LEASH: float = 4.0
## Parte del avance esperado por debajo de la cual está clavado.
const WEDGED_SHARE: float = 0.4


static func step(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition, dt: float) -> void:
	if Respawn.update(state, input, tuning, stats, world, track):
		return

	var angles: Vector3 = Basis(state.rotation).get_euler()
	var pitch: float = angles.x
	var yaw: float = angles.y
	var roll: float = angles.z

	var steer: float = input.steer * Stagger.steer_factor(state)
	_update_cruise(state, input, tuning, stats, dt)

	var yaw_rate: float = lerpf(state.angular_velocity.y,
			-steer * tuning.turn_rate_for(stats), minf(1.0, tuning.yaw_response * dt))
	yaw += (yaw_rate + Stagger.yaw_rate(state, Stagger.AIR_SWING_DEGREES)) * dt
	roll = lerpf(roll, -steer * deg_to_rad(tuning.bank_degrees) + Stagger.roll(state),
			minf(1.0, tuning.bank_response * dt))
	var max_pitch: float = deg_to_rad(tuning.max_pitch_degrees)

	# Límite suave: cuánto se penetró en la franja del borde (0 a 1).
	var margin: float = tuning.corridor_soft_margin
	var edge: ArenaBounds.Frame = ArenaBounds.corridor(track, state.position,
			state.track_offset, margin)
	var center: Vector3 = edge.center
	var along: Vector3 = edge.along
	var side: Vector3 = edge.side
	var lateral: float = (state.position - center).dot(side)
	var outward: float = clampf(
			(absf(lateral) - (edge.half_width - margin)) / margin, 0.0, 1.0)

	# Velocidad vertical: la pendiente de la curva más lo que pide la altura.
	var relative: float = state.position.y - center.y
	var climb: float = climb_to(state, update_height(state, input, relative, tuning, dt),
			relative, tuning)
	var heading: Vector3 = -Basis.from_euler(Vector3(0.0, yaw, 0.0)).z
	var flat := Vector2(along.x, along.z)
	if flat.length() > 0.1:
		climb += along.y / flat.length() * Vector2(heading.x, heading.z).dot(flat.normalized()) \
				* state.cruise_speed * cos(pitch)
	var limit: float = sin(max_pitch)
	var pitch_target: float = asin(clampf(climb / maxf(state.cruise_speed, 1.0), -limit, limit))
	pitch = move_toward(pitch, pitch_target, deg_to_rad(tuning.pitch_rate_degrees) * dt)
	pitch = clampf(pitch, -max_pitch, max_pitch)

	var forward: Vector3 = -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z
	if outward > 0.0 and forward.dot(side * signf(lateral)) > 0.0:
		var tangent: Vector3 = along if forward.dot(along) >= 0.0 else -along
		yaw = turn_toward(yaw, forward, tangent,
				tuning.corridor_steer_rate * outward * dt)
		forward = -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z

	var velocity: Vector3 = forward * state.cruise_speed
	velocity -= side * (signf(lateral) * outward * tuning.corridor_push)
	velocity += state.knock_velocity
	state.knock_velocity *= exp(-tuning.knock_decay * dt)
	if state.knock_velocity.length_squared() < 0.01:
		state.knock_velocity = Vector3.ZERO

	var start: Vector3 = state.position
	var target: Vector3 = _clamp_to_corridor(start + velocity * dt, state.track_offset, track,
			tuning)
	state.linear_velocity = velocity
	var wall: SimHit = VehicleMotion.move(state, target - start, tuning, world)
	state.position = _clamp_to_corridor(state.position, state.track_offset, track, tuning)
	# En un rincón de la arena las paredes y el borde lo devuelven unas contra otros y queda
	# clavado: si casi no avanzó, gira siempre hacia el mismo lado hasta encontrar la salida.
	var wedged: bool = track.is_arena() \
			and state.position.distance_to(start) < state.cruise_speed * dt * WEDGED_SHARE
	if wedged:
		yaw += tuning.obstacle_deflect_rate * dt
		# Rozando un canto el barrido puede no dejarlo avanzar: se separa de la pared.
		if wall != null:
			var off := Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
			VehicleMotion.move(state, off * tuning.wing_push * dt, tuning, world)
	elif wall != null:
		var away := Vector3(wall.normal.x, 0.0, wall.normal.z)
		if away.length_squared() > 0.01 and forward.dot(away) < 0.0:
			away = away.normalized()
			var tangent: Vector3 = forward - away * forward.dot(away)
			tangent.y = 0.0
			# De frente contra una columna se elige siempre el mismo lado.
			if tangent.length() < 0.3:
				tangent = away.cross(Vector3.UP)
			yaw = turn_toward(yaw, forward, tangent.normalized() + away * 0.3,
					tuning.obstacle_deflect_rate * dt)
	if tuning.wing_half_span > 0.0:
		yaw = _wing_contacts(state, start, yaw, forward, tuning, world, track, dt)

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


## La altura buscada sube o baja mientras se mantiene el mando, en proporción a él, y al
## soltarlo se conserva. relative es la altura real. Devuelve la parte del mando que cuenta.
static func update_height(state: VehicleState, input: VehicleInput, relative: float,
		tuning: VehicleTuning, dt: float) -> float:
	if absf(input.pitch) <= PITCH_DEADZONE:
		return 0.0
	var wanted: float = state.flight_height + input.pitch * tuning.climb_rate * dt
	wanted = clampf(wanted, relative - HEIGHT_LEASH, relative + HEIGHT_LEASH)
	state.flight_height = clampf(wanted, tuning.min_height, tuning.max_height)
	# En el tope ya no empuja.
	return input.pitch if state.flight_height == wanted else 0.0


## Velocidad vertical hacia la altura buscada: la del mando más la corrección. La altura
## buscada va climb_lead por delante, así al soltar no se pasa.
static func climb_to(state: VehicleState, pitch: float, relative: float,
		tuning: VehicleTuning, goal: float = NAN) -> float:
	var target: float = state.flight_height if is_nan(goal) else goal
	var push: float = pitch * tuning.climb_rate
	return clampf(push + (target - relative - push * tuning.climb_lead) * tuning.climb_response,
			-tuning.climb_rate, tuning.climb_rate)


# Las puntas de ala apartan el avión, pero nunca lo frenan: si chocan las dos
# (paso angosto) no se hace nada y manda la esfera del fuselaje.
static func _wing_contacts(state: VehicleState, start: Vector3, yaw: float, forward: Vector3,
		tuning: VehicleTuning, world: SimWorld, track: TrackDefinition, dt: float) -> float:
	var basis := Basis(state.rotation)
	var radius: float = tuning.wing_radius
	var root: Vector3 = state.position + basis * tuning.wing_offset
	var travel: Vector3 = state.position - start
	var span: Vector3 = basis.x * (tuning.wing_half_span - tuning.wing_radius)
	var touched: int = 0
	var away := Vector3.ZERO
	for end: float in [-1.0, 1.0]:
		var tip: Vector3 = root + span * end
		var hit: SimHit = world.sweep_sphere(tip - travel, travel, radius)
		if not hit.hit:
			# Lo que quedó entre el fuselaje y la punta.
			hit = world.raycast(root, tip + basis.x * (end * radius))
		if hit.hit and hit.normal.y < VehicleMotion.FLOOR_NORMAL_Y:
			touched += 1
			away = -Vector3(basis.x.x, 0.0, basis.x.z).normalized() * end
	if touched != 1:
		return yaw
	VehicleMotion.move(state, away * tuning.wing_push * dt, tuning, world)
	state.position = _clamp_to_corridor(state.position, state.track_offset, track, tuning)
	return turn_toward(yaw, forward, forward + away * 0.3,
			tuning.obstacle_deflect_rate * 0.35 * dt)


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


static func turn_toward(yaw: float, forward: Vector3, target: Vector3, max_angle: float) -> float:
	var from := Vector2(forward.x, forward.z)
	var to := Vector2(target.x, target.z)
	# En el plano XZ el ángulo de Vector2 es opuesto al giro sobre +Y.
	return yaw + clampf(-from.angle_to(to), -max_angle, max_angle)


static func _clamp_to_corridor(position: Vector3, hint: float, track: TrackDefinition,
		tuning: VehicleTuning) -> Vector3:
	var top: float = minf(track.corridor_max_height, tuning.max_height)
	if track.is_arena():
		position = ArenaBounds.clamp_position(track.arena, position)
		position.y = clampf(position.y, track.corridor_min_height, top)
		return position
	var offset: float = track.closest_offset_near(position, hint)
	var center: Vector3 = track.point_at(offset)
	var side: Vector3 = track.side_at(offset)
	var lateral: float = (position - center).dot(side)
	var limited: float = clampf(lateral, -track.corridor_half_width, track.corridor_half_width)
	position += side * (limited - lateral)
	position.y = clampf(position.y, center.y + track.corridor_min_height, center.y + top)
	return position
