class_name SpaceProfile
extends RefCounted
## Perfil espacial: flota a altura libre sobre la curva con inercia y esquiva de costado. No hay
## ruedas ni superficies: sobre los huecos sigue la curva.

## Volante mínimo para que la pulsación de derrape sea una esquiva.
const DASH_STEER: float = 0.2
## Rigidez del borde del corredor: la velocidad persiste, así que el empuje es una aceleración.
const CORRIDOR_STIFFNESS: float = 5.0
## Donde el piso supera a la curva (rampas y bordes de salto) flota sobre él. Se mira
## también por delante, para empezar a subir antes de llegar.
const FLOOR_PROBES: Array[float] = [0.0, 5.0, 10.0, 16.0, 22.0]
const FLOOR_CLEARANCE: float = 1.8
## Cuánto sobre la curva se busca el piso como mínimo (rampas y bordes); volando más alto se
## busca desde la nave, para quedar sobre los muebles que ya pasó por encima.
const FLOOR_SEARCH: float = 5.0
## Cambio de velocidad vertical (u/s²): sin tope, cada borde de rampa daba un salto en seco.
const LIFT_ACCELERATION: float = 300.0


static func step(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition, dt: float) -> void:
	if Respawn.update(state, input, tuning, stats, world, track):
		return

	var angles: Vector3 = Basis(state.rotation).get_euler()
	var pitch: float = angles.x
	var yaw: float = angles.y
	var roll: float = angles.z

	var max_speed: float = tuning.max_speed_for(stats)
	if state.slow_ticks > 0:
		max_speed *= state.slow_factor
	var turbo: bool = state.turbo_ticks > 0
	if turbo:
		max_speed *= tuning.turbo_speed_factor

	# Giro como el auto: depende de la velocidad y es nulo detenido.
	var planar_velocity := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
	var forward_speed: float = planar_velocity.dot(_heading(yaw))
	var steer_scale: float = clampf(absf(forward_speed) / tuning.full_steer_speed, 0.0, 1.0)
	steer_scale *= lerpf(1.0, tuning.high_speed_turn_factor,
			clampf(absf(forward_speed) / max_speed, 0.0, 1.0))
	var yaw_target: float = -input.steer * tuning.turn_rate_for(stats) * steer_scale \
			* signf(forward_speed) * Stagger.steer_factor(state)
	var yaw_rate: float = lerpf(state.angular_velocity.y, yaw_target,
			minf(1.0, tuning.steer_response * dt))
	if absf(yaw_rate) < 0.001:
		yaw_rate = 0.0
	yaw += (yaw_rate + Stagger.yaw_rate(state, Stagger.AIR_SWING_DEGREES)) * dt

	var forward: Vector3 = _heading(yaw)
	var right: Vector3 = forward.cross(Vector3.UP)
	var ahead: float = planar_velocity.dot(forward)
	var lateral: float = planar_velocity.dot(right)
	# Lo que queda de la esquiva se aparta: ni suma ni quita velocidad de avance.
	var damping: float = Stagger.grip(state, tuning.glide_damping)
	var dashed: float = _dash_left(state, tuning, lateral, dt)
	lateral -= dashed
	ahead = GroundProfile.drive(ahead, input, tuning, stats, max_speed, 1.0, turbo, dt)
	var slid: float = lateral * exp(-damping * dt)
	# Parte de la inercia lateral vuelve al frente, como el agarre del auto.
	if ahead > 0.0:
		var kept: float = sqrt(maxf(0.0, ahead * ahead + lateral * lateral - slid * slid))
		ahead = lerpf(ahead, kept, tuning.grip_speed_retention)
	var planar := Vector2(ahead, slid)
	var planar_speed: float = planar.length()
	if planar_speed > max_speed:
		planar *= maxf(max_speed, planar_speed - tuning.overspeed_deceleration * dt) \
				/ planar_speed
	if planar.length_squared() < 0.0025 and input.throttle <= 0.0 and input.brake <= 0.0:
		planar = Vector2.ZERO
	planar.y += dashed * exp(-damping * dt)
	planar.y += _new_dash(state, input, tuning)

	# Límite suave: cuánto se penetró en la franja del borde (0 a 1).
	var margin: float = tuning.corridor_soft_margin
	var edge: ArenaBounds.Frame = ArenaBounds.corridor(track, state.position,
			state.track_offset, margin)
	var center: Vector3 = edge.center
	var along: Vector3 = edge.along
	var side: Vector3 = edge.side
	var off_center: float = (state.position - center).dot(side)
	var outward: float = clampf(
			(absf(off_center) - (edge.half_width - margin)) / margin, 0.0, 1.0)

	var velocity: Vector3 = forward * planar.x + right * planar.y
	# Altura: la pendiente de la curva más lo que pide la altura buscada o el piso.
	var relative: float = state.position.y - center.y
	var pitch_input: float = AirProfile.update_height(state, input, relative, tuning, dt)
	var height: float = _target_height(state.position, center, along, velocity,
			state.flight_height, tuning, world)
	# El piso que lo levanta manda sobre el mando.
	var climb: float = AirProfile.climb_to(state, pitch_input if height == state.flight_height
			else 0.0, relative, tuning, height)
	var slope: float = 0.0
	var flat := Vector2(along.x, along.z)
	if flat.length() > 0.1:
		slope = along.y / flat.length()
		climb += slope * Vector2(velocity.x, velocity.z).dot(flat.normalized())
	if outward > 0.0:
		if forward.dot(side * signf(off_center)) > 0.0:
			var tangent: Vector3 = along if forward.dot(along) >= 0.0 else -along
			yaw = AirProfile.turn_toward(yaw, forward, tangent,
					tuning.corridor_steer_rate * outward * dt)
		velocity -= side * (signf(off_center) * outward * tuning.corridor_push
				* CORRIDOR_STIFFNESS * dt)
	# El propulsor de salto es el único empuje que se suma aparte; los choques van a la velocidad.
	var lift: float = clampf(state.linear_velocity.y - state.knock_velocity.y,
			climb - tuning.climb_rate * 2.0, climb + tuning.climb_rate * 2.0)
	velocity.y = move_toward(lift, climb, LIFT_ACCELERATION * dt) + state.knock_velocity.y
	state.knock_velocity *= exp(-tuning.knock_decay * dt)
	if state.knock_velocity.length_squared() < 0.01:
		state.knock_velocity = Vector3.ZERO
	state.linear_velocity = velocity

	state.rotation = Basis(Vector3.UP, yaw).get_rotation_quaternion()
	var wall: SimHit = VehicleMotion.move(state, velocity * dt, tuning, world)
	_clamp_lateral(state, track)
	if wall != null:
		GroundProfile.align_to_wall(state, wall.normal, tuning.wall_align_rate * dt)
		yaw = Basis(state.rotation).get_euler().y

	var max_pitch: float = deg_to_rad(tuning.max_pitch_degrees)
	var nose: float = 0.0
	if flat.length() > 0.1:
		nose = atan(slope * Vector2(forward.x, forward.z).dot(flat.normalized()))
	pitch = move_toward(pitch, clampf(nose, -max_pitch, max_pitch),
			deg_to_rad(tuning.pitch_rate_degrees) * dt)
	roll = lerpf(roll, -input.steer * Stagger.steer_factor(state)
			* deg_to_rad(tuning.bank_degrees) + Stagger.roll(state),
			minf(1.0, tuning.bank_response * dt))
	state.angular_velocity = Vector3(0.0, yaw_rate, 0.0)
	state.rotation = Basis.from_euler(Vector3(pitch, yaw, roll)) \
			.get_rotation_quaternion().normalized()
	state.grounded = false
	if state.turbo_ticks > 0:
		state.turbo_ticks -= 1


# Altura sobre la curva: la buscada, o más si el piso de debajo o de adelante la supera.
static func _target_height(position: Vector3, center: Vector3, along: Vector3,
		velocity: Vector3, wanted: float, tuning: VehicleTuning, world: SimWorld) -> float:
	var height: float = wanted
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var direction: Vector3 = planar.normalized()
	var flat := Vector3(along.x, 0.0, along.z)
	var slope: float = along.y / flat.length() if flat.length() > 0.1 else 0.0
	for probe: float in FLOOR_PROBES:
		var distance: float = probe * tuning.speed_scale
		var point: Vector3 = position + direction * distance
		var base: float = center.y + slope * planar.dot(flat.normalized()) \
				/ maxf(planar.length(), 1.0) * distance
		var from: float = maxf(base + FLOOR_SEARCH, position.y + 0.5)
		var hit: SimHit = world.raycast(Vector3(point.x, from, point.z),
				Vector3(point.x, base - 1.0, point.z))
		if hit.hit and hit.normal.y > VehicleMotion.FLOOR_NORMAL_Y:
			height = maxf(height, hit.position.y - base + FLOOR_CLEARANCE)
	return height


static func _heading(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


# Parte de la velocidad lateral que todavía es de la última esquiva. Sale de los pasos
# transcurridos; no puede ser mayor que lo que queda hacia ese lado (una pared la anula).
static func _dash_left(state: VehicleState, tuning: VehicleTuning, lateral: float,
		dt: float) -> float:
	if state.dash_ticks == 0:
		return 0.0
	var side: float = signf(state.dash_ticks)
	var elapsed: int = maxi(0, tuning.dash_cooldown_ticks - absi(state.dash_ticks) - 1)
	var left: float = tuning.dash_speed * exp(-tuning.glide_damping * elapsed * dt)
	return side * clampf(lateral * side, 0.0, left)


# Un esquive por pulsación; drift_ticks recuerda que la tecla sigue apretada.
static func _new_dash(state: VehicleState, input: VehicleInput, tuning: VehicleTuning) -> float:
	var pressed: bool = input.drift and state.drift_ticks == 0
	state.drift_ticks = 1 if input.drift else 0
	if not pressed or absf(input.steer) <= DASH_STEER or state.dash_ticks != 0 \
			or not state.is_active():
		return 0.0
	var side: int = 1 if input.steer > 0.0 else -1
	state.dash_ticks = side * tuning.dash_cooldown_ticks
	return side * tuning.dash_speed


# Como el corredor de los aviones, pero solo de costado: la altura es libre.
static func _clamp_lateral(state: VehicleState, track: TrackDefinition) -> void:
	if track.is_arena():
		state.position = ArenaBounds.clamp_position(track.arena, state.position)
		return
	var offset: float = track.closest_offset_near(state.position, state.track_offset)
	var side: Vector3 = track.side_at(offset)
	var lateral: float = (state.position - track.point_at(offset)).dot(side)
	state.position += side * (clampf(lateral, -track.corridor_half_width,
			track.corridor_half_width) - lateral)
