class_name VehicleMotion
extends RefCounted
## Movimiento común a los perfiles: colisión con geometría y reaparición.

const RESPAWN_TICKS: int = 120
const MAX_SLIDES: int = 3
const SKIN: float = 0.02
## Normales con esta componente vertical o más se consideran suelo.
const FLOOR_NORMAL_Y: float = 0.6


## Mueve el vehículo deslizando contra la geometría. Devuelve el primer contacto
## con una pared u obstáculo, o null.
static func move(state: VehicleState, motion: Vector3, radius: float, world: SimWorld) -> SimHit:
	var wall: SimHit = null
	var overlap: SimHit = world.overlap_sphere(state.position, radius)
	if overlap.hit:
		var depth: float = radius - state.position.distance_to(overlap.position)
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
		var hit: SimHit = world.sweep_sphere(state.position, remaining, radius)
		if not hit.hit:
			state.position += remaining
			break
		state.position += remaining * hit.fraction + hit.normal * SKIN
		state.linear_velocity = _remove_into(state.linear_velocity, hit.normal)
		remaining = _remove_into(remaining * (1.0 - hit.fraction), hit.normal)
		if wall == null and hit.normal.y < FLOOR_NORMAL_Y:
			wall = hit
	return wall


## Gestiona la reaparición. Devuelve true si el vehículo no debe avanzar este paso.
static func update_respawn(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition) -> bool:
	if state.respawn_ticks > 0:
		state.respawn_ticks -= 1
		if state.respawn_ticks == 0:
			var offset: float = track.closest_offset(state.position)
			var point: Vector3 = track.point_at(offset)
			if tuning.category == VehicleState.Category.AIR:
				point.y += tuning.flight_height
			place(state, point, track.direction_at(offset), tuning, stats, world)
		return true
	if input.respawn or state.position.y < track.fall_height:
		state.respawn_ticks = RESPAWN_TICKS
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		state.drift_ticks = 0
		state.turbo_ticks = 0
		return true
	return false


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
	state.turbo_ticks = 0
	state.respawn_ticks = 0
	state.cruise_speed = 0.0
	if tuning.category == VehicleState.Category.AIR:
		state.cruise_speed = tuning.min_speed_for(stats)
		state.linear_velocity = flat * state.cruise_speed
		return
	var ground: SimHit = world.raycast(point + Vector3.UP * 8.0, point + Vector3.DOWN * 4.0)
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
