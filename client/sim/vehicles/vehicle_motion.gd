class_name VehicleMotion
extends RefCounted
## Movimiento común a los perfiles: colisión con geometría y colocación.

## Altura desde la que se busca el suelo: menor que la separación entre niveles.
const PROBE_UP: float = 4.5
const MAX_SLIDES: int = 3
const SKIN: float = 0.02
## Normales con esta componente vertical o más se consideran suelo.
const FLOOR_NORMAL_Y: float = 0.6


## Mueve el vehículo deslizando contra la geometría. Devuelve el primer contacto
## con una pared u obstáculo, o null.
static func move(state: VehicleState, motion: Vector3, tuning: VehicleTuning,
		world: SimWorld) -> SimHit:
	var radius: float = tuning.collision_radius * state.size()
	var raised: Vector3 = lift(state, tuning.collision_radius)
	var wall: SimHit = null
	var overlap: SimHit = world.overlap_sphere(state.position + raised, radius)
	if overlap.hit:
		# Con el centro dentro de un macizo, la distancia al contacto se suma al radio.
		var depth: float = radius \
				- (state.position + raised - overlap.position).dot(overlap.normal)
		if depth > 0.0:
			state.position += overlap.normal * (depth + SKIN)
			state.linear_velocity = _remove_into(state.linear_velocity, overlap.normal)
			motion = _remove_into(motion, overlap.normal)
			if overlap.normal.y < FLOOR_NORMAL_Y:
				wall = overlap
	var remaining: Vector3 = motion
	for index: int in MAX_SLIDES:
		if remaining.length_squared() < 0.0000001:
			break
		var hit: SimHit = world.sweep_sphere(state.position + raised, remaining, radius)
		if not hit.hit:
			state.position += remaining
			break
		state.position += remaining * hit.fraction + hit.normal * SKIN
		state.linear_velocity = _remove_into(state.linear_velocity, hit.normal)
		remaining = _remove_into(remaining * (1.0 - hit.fraction), hit.normal)
		if wall == null and hit.normal.y < FLOOR_NORMAL_Y:
			wall = hit
	return wall


## Cuánto sube el centro del volumen de un auto que crece, para que su parte baja quede donde
## estaba y no toque el piso. radius es el de tamaño normal. Nulo en los demás.
static func lift(state: VehicleState, radius: float) -> Vector3:
	if state.giant_ticks <= 0 or state.category != VehicleState.Category.GROUND:
		return Vector3.ZERO
	return Basis(state.rotation).y * (radius * (state.size() - 1.0))


## Coloca el vehículo quieto (el aéreo, a velocidad mínima) mirando hacia forward.
## El terrestre se apoya sobre el suelo que haya bajo el punto.
static func place(state: VehicleState, point: Vector3, forward: Vector3, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld) -> void:
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	state.position = point
	state.rotation = rotation_from(flat, Vector3.UP)
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	state.grounded = false
	state.drift_ticks = 0
	state.dash_ticks = 0
	state.turbo_ticks = 0
	state.respawn_ticks = 0
	state.falling = false
	state.cruise_speed = 0.0
	state.knock_velocity = Vector3.ZERO
	state.slow_ticks = 0
	state.slow_factor = 1.0
	state.stuck_ticks = 0
	state.wrong_way_ticks = 0
	state.bump_ticks = 0
	Stagger.clear(state)
	state.tilt_ticks = 0
	state.smoke_ticks = 0
	state.burst_ticks = 0
	state.magnet_ticks = 0
	state.giant_ticks = 0
	state.pitch_held = 0
	state.air_ticks = 0
	state.bounce_ticks = 0
	state.landing_speed = 0.0
	if tuning.category == VehicleState.Category.AIR:
		state.cruise_speed = tuning.min_speed_for(stats)
		state.linear_velocity = flat * state.cruise_speed
		return
	# La nave queda flotando donde se la puso.
	if tuning.category == VehicleState.Category.SPACE:
		return
	var ground: SimHit = world.raycast(point + Vector3.UP * PROBE_UP, point + Vector3.DOWN * 4.0)
	if ground.hit:
		state.position = ground.position + Vector3.UP * tuning.ride_height
		state.grounded = true


static func rotation_from(forward: Vector3, up: Vector3) -> Quaternion:
	var right: Vector3 = forward.cross(up).normalized()
	var back: Vector3 = right.cross(up).normalized()
	return Basis(right, up, back).orthonormalized().get_rotation_quaternion().normalized()


static func _remove_into(vector: Vector3, normal: Vector3) -> Vector3:
	var into: float = vector.dot(normal)
	return vector - normal * into if into < 0.0 else vector
