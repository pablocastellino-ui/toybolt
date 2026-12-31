class_name GroundProfile
extends RefCounted
## Perfil terrestre: suspensión de cuatro rayos, agarre lateral y derrape con turbo.

## Pasos mínimos en el aire para que una caída rebote.
const BOUNCE_MIN_AIR: int = 4
const BOUNCE_TIMEOUT: int = 20
## Un roce con una rampa endereza el rumbo tantas veces más rápido que una pared.
const GRAZE_ALIGN: float = 3.0
## Desnivel desde el que la rampa se distingue del suelo.
const RAMP_STEP: float = 0.12


static func step(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition, dt: float) -> void:
	if Respawn.update(state, input, tuning, stats, world, track):
		return

	var basis := Basis(state.rotation)
	var up: Vector3 = basis.y
	var forward: Vector3 = -basis.z

	# Suspensión: distancia media y normal de las ruedas que apoyan.
	var rest: float = tuning.ride_height + tuning.gravity / tuning.suspension_stiffness
	var sticking: bool = state.grounded and state.air_ticks == 0
	var reach: float = rest + (tuning.ground_stick_reach if sticking
			else tuning.suspension_reach)
	var contacts: int = 0
	var distance: float = 0.0
	var normal := Vector3.ZERO
	var surface: SurfaceProperties = null
	var ramp_side: float = _ramp_side(state, tuning, reach, world)
	if ramp_side != 0.0 and state.linear_velocity.dot(forward) > Tilt.MIN_SPEED:
		Tilt.begin(state, ramp_side)
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var from: Vector3 = state.position + basis.x * (side * tuning.wheel_half_width) \
					+ forward * (end * tuning.wheel_half_length)
			# En dos ruedas solo apoyan las del lado opuesto a la rampa.
			if ramp_side == side and state.tilt_ticks != 0:
				continue
			var hit: SimHit = world.raycast(from, from - up * reach)
			if hit.hit and hit.normal.y > VehicleMotion.FLOOR_NORMAL_Y:
				contacts += 1
				distance += hit.fraction * reach
				normal += hit.normal
				if hit.surface != null and (surface == null or not surface.overlay):
					surface = hit.surface
	state.grounded = contacts >= 2
	var grip_factor: float = surface.grip if surface != null else 1.0
	var speed_factor: float = surface.max_speed if surface != null else 1.0
	var brake_factor: float = surface.braking if surface != null else 1.0
	var turn_factor: float = surface.turn if surface != null else 1.0
	var drag_factor: float = surface.drag if surface != null else 1.0
	var lift: float = surface.lift if surface != null else 0.0
	state.bounce_ticks = maxi(0, state.bounce_ticks - 1)

	var max_speed: float = tuning.max_speed_for(stats) * speed_factor
	if state.slow_ticks > 0:
		max_speed *= state.slow_factor
	var turbo: bool = state.turbo_ticks > 0
	if turbo:
		max_speed *= tuning.turbo_speed_factor

	_update_drift(state, input, tuning, state.linear_velocity.dot(forward))
	var drifting: bool = input.drift and state.drift_ticks > 0 and state.grounded

	# Giro: depende de la velocidad y es nulo con el vehículo detenido.
	var forward_speed: float = state.linear_velocity.dot(forward)
	var steer_scale: float = clampf(absf(forward_speed) / tuning.full_steer_speed, 0.0, 1.0)
	steer_scale *= lerpf(1.0, tuning.high_speed_turn_factor,
			clampf(absf(forward_speed) / max_speed, 0.0, 1.0))
	var hopping: bool = state.bounce_ticks > 0
	var yaw_target: float = -input.steer * tuning.turn_rate_for(stats) * steer_scale \
			* signf(forward_speed) * Stagger.steer_factor(state) * Tilt.steer_factor(state) \
			* turn_factor
	if drifting:
		yaw_target *= tuning.drift_turn_factor
	if not state.grounded:
		yaw_target *= tuning.bounce_turn_factor if hopping else tuning.air_turn_factor
	var yaw_rate: float = lerpf(state.angular_velocity.dot(up), yaw_target,
			minf(1.0, tuning.steer_response * dt))
	if absf(yaw_rate) < 0.001:
		yaw_rate = 0.0

	# Orientación: la vertical del auto sigue al suelo y nunca se da vuelta.
	var target_up: Vector3 = normal.normalized() if state.grounded else Vector3.UP
	var align: float = tuning.align_rate if state.grounded else tuning.air_align_rate
	var new_up: Vector3 = up.lerp(target_up, minf(1.0, align * dt)).normalized()
	forward = forward.rotated(up,
			(yaw_rate + Stagger.yaw_rate(state, Stagger.GROUND_SWING_DEGREES)
			+ Tilt.yaw_rate(state)) * dt)
	forward = (forward - new_up * forward.dot(new_up)).normalized()
	var right: Vector3 = forward.cross(new_up).normalized()
	state.rotation = VehicleMotion.rotation_from(forward, new_up)
	state.angular_velocity = new_up * yaw_rate

	var velocity: Vector3 = state.linear_velocity
	if state.grounded:
		var ahead: float = velocity.dot(forward)
		var lateral: float = velocity.dot(right)
		var vertical: float = velocity.dot(new_up)
		var height: float = distance / contacts
		var rebound: float = -1.0
		# Tras un salto, la suspensión no actúa hasta llegar a su largo de reposo.
		if state.air_ticks > 0:
			var fall: float = -velocity.dot(normal.normalized())
			if fall >= 0.0 and (height <= rest + fall * dt
					or (state.bounce_ticks == 0 and fall < 1.5)):
				if state.bounce_ticks == 0 and state.air_ticks >= BOUNCE_MIN_AIR \
						and fall > tuning.bounce_min_speed:
					state.landing_speed = fall
					state.bounce_ticks = BOUNCE_TIMEOUT
					rebound = minf(tuning.bounce_max_speed, fall * tuning.bounce_factor)
					state.air_ticks = 1
				else:
					state.bounce_ticks = 0
					state.air_ticks = 0
			else:
				state.air_ticks += 1
		if rebound >= 0.0:
			vertical = rebound
		else:
			var spring: float = 0.0
			if state.air_ticks == 0 and height <= rest + tuning.suspension_reach:
				spring = maxf(0.0, tuning.suspension_stiffness * (rest - height)
						- tuning.suspension_damping * vertical)
			elif state.air_ticks == 0 and height > rest:
				spring = -tuning.ground_stick_acceleration
			vertical += (spring - tuning.gravity * new_up.y) * dt
		ahead = drive(ahead, input, tuning, stats, max_speed, brake_factor, turbo, dt)
		var grip: float = tuning.drift_grip
		if not drifting:
			grip = lerpf(tuning.grip, tuning.turn_grip, absf(input.steer)
					* clampf(forward_speed / tuning.max_speed_for(stats), 0.0, 1.0))
		grip = Stagger.grip(state, grip)
		var slid: float = lateral * exp(-grip * grip_factor * dt)
		# El agarre redirige la marcha hacia el frente en lugar de frenar.
		if ahead > 0.0:
			var kept: float = sqrt(maxf(0.0, ahead * ahead + lateral * lateral - slid * slid))
			ahead = lerpf(ahead, kept, tuning.grip_speed_retention)
		lateral = slid
		# El borde de la rampa lo aparta antes de levantarlo.
		if ramp_side != 0.0 and state.tilt_ticks != 0:
			lateral = -ramp_side * maxf(-ramp_side * lateral, Tilt.PUSH_SPEED)
		var planar := Vector2(ahead, lateral)
		var planar_speed: float = planar.length()
		if planar_speed > max_speed:
			planar *= maxf(max_speed, planar_speed
					- tuning.overspeed_deceleration * drag_factor * dt) \
					/ planar_speed
		if planar.length_squared() < 0.0025 and input.throttle <= 0.0 and input.brake <= 0.0:
			planar = Vector2.ZERO
		velocity = forward * planar.x + right * planar.y + new_up * vertical
	else:
		state.air_ticks += 1
		# En el saltito la marcha sigue al volante, como apoyado.
		if state.bounce_ticks > 0:
			velocity = velocity.rotated(Vector3.UP, yaw_rate * dt)
		velocity.y -= tuning.gravity * dt
	# Loma y cartón no catapultan: ni con turbo se sale más rápido hacia arriba.
	if lift > 0.0:
		velocity.y = minf(velocity.y, lift)
	state.linear_velocity = velocity

	var wall: SimHit = VehicleMotion.move(state, velocity * dt, tuning, world)
	# Deslizar por la pendiente también empuja hacia arriba.
	if lift > 0.0:
		state.linear_velocity.y = minf(state.linear_velocity.y, lift)
	if wall != null:
		var grazed: bool = Tilt.graze(state, wall, velocity)
		align_to_wall(state, wall.normal,
				tuning.wall_align_rate * (GRAZE_ALIGN if grazed else 1.0) * dt)
	if state.turbo_ticks > 0:
		state.turbo_ticks -= 1


# Lado cuyas ruedas pisan una rampa que el auto no alcanzó a tomar (1, derecha); 0 si no hay.
# Con el centro sobre la rampa la toma, aunque le quede un lado afuera.
static func _ramp_side(state: VehicleState, tuning: VehicleTuning, reach: float,
		world: SimWorld) -> float:
	var basis := Basis(state.rotation)
	var down: Vector3 = -basis.y * reach
	var on_ramp: Array[bool] = [false, false]
	var height: float = -INF
	for index: int in 2:
		for end: float in [-1.0, 1.0]:
			var from: Vector3 = state.position - basis.z * (end * tuning.wheel_half_length) \
					+ basis.x * ((index * 2.0 - 1.0) * tuning.wheel_half_width)
			var hit: SimHit = world.raycast(from, from + down)
			if hit.hit and hit.surface != null and hit.surface.ramp:
				on_ramp[index] = true
				height = maxf(height, hit.position.y)
	if on_ramp[0] and on_ramp[1]:
		Tilt.finish(state)
	if on_ramp[0] == on_ramp[1]:
		return 0.0
	var middle: SimHit = world.raycast(state.position, state.position + down)
	# Al pie la rampa y el suelo están a ras: ahí todavía no se sabe cuál pisa.
	if not middle.hit or (middle.surface != null and middle.surface.ramp) \
			or height - middle.position.y < RAMP_STEP:
		return 0.0
	return 1.0 if on_ramp[1] else -1.0


## Velocidad de avance según acelerador y freno; la usa también la nave.
static func drive(speed: float, input: VehicleInput, tuning: VehicleTuning, stats: VehicleStats,
		max_speed: float, brake_factor: float, turbo: bool, dt: float) -> float:
	var acceleration: float = tuning.acceleration_for(stats)
	if input.brake > 0.0:
		if speed > 0.5:
			return maxf(0.0,
					speed - tuning.brake_deceleration * brake_factor * input.brake * dt)
		return move_toward(speed, -tuning.reverse_speed * input.brake,
				acceleration * input.brake * dt)
	if input.throttle > 0.0 or turbo:
		if speed >= max_speed:
			return speed
		var push: float = acceleration * input.throttle \
				* (1.0 - pow(maxf(speed, 0.0) / max_speed, 3.0))
		if speed < 0.0:
			push = tuning.brake_deceleration * input.throttle
		if turbo:
			push += tuning.turbo_acceleration
		return minf(max_speed, speed + push * dt)
	return move_toward(speed, 0.0, tuning.coast_deceleration * dt)


# El derrape carga mientras se mantiene girando; al soltar, la carga da turbo.
static func _update_drift(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		forward_speed: float) -> void:
	if not input.drift:
		if state.drift_ticks >= tuning.drift_min_ticks:
			var charge: float = clampf(
					float(state.drift_ticks - tuning.drift_min_ticks)
					/ maxi(1, tuning.drift_full_ticks - tuning.drift_min_ticks), 0.0, 1.0)
			state.turbo_ticks = maxi(state.turbo_ticks, roundi(
					lerpf(tuning.turbo_min_ticks, tuning.turbo_max_ticks, charge)))
		state.drift_ticks = 0
		return
	if forward_speed < tuning.drift_min_speed * 0.5:
		state.drift_ticks = 0
	elif state.grounded and forward_speed >= tuning.drift_min_speed and absf(input.steer) > 0.1:
		state.drift_ticks = mini(state.drift_ticks + 1, tuning.drift_full_ticks)


static func align_to_wall(state: VehicleState, wall_normal: Vector3, max_angle: float) -> void:
	var basis := Basis(state.rotation)
	var forward: Vector3 = -basis.z
	var into: float = forward.dot(wall_normal)
	if into >= -0.05:
		return
	var tangent: Vector3 = forward - wall_normal * into
	# De frente no se endereza: hay que retroceder.
	if tangent.length() < 0.25:
		return
	var angle: float = forward.signed_angle_to(tangent, basis.y)
	forward = forward.rotated(basis.y, clampf(angle, -max_angle, max_angle))
	state.rotation = VehicleMotion.rotation_from(forward, basis.y)
