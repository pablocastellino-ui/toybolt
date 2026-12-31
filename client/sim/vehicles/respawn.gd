class_name Respawn
extends RefCounted
## Reaparición: espera, punto de destino y detección de atascos.

const TICKS: int = 120
const STUCK_TICKS: int = 180
const STUCK_DISTANCE: float = 3.0
## Distancia detrás de la meta si todavía no se cruzó ningún punto de control.
const BEFORE_LINE: float = 12.0
## Quien cae y ya no baja a esta velocidad golpeó algo, aunque no haya apoyado las ruedas.
const CRASH_SPEED: float = 7.5
const LANE_SPACING: float = 2.8
## Los aviones necesitan más separación por las alas.
const AIR_LANE_SPACING: float = 4.8
const ROW_SPACING: float = 3.5


## Gestiona la reaparición. Devuelve true si el vehículo no debe avanzar este paso.
static func update(state: VehicleState, input: VehicleInput, tuning: VehicleTuning,
		stats: VehicleStats, world: SimWorld, track: TrackDefinition) -> bool:
	if state.respawn_ticks > 0:
		state.respawn_ticks -= 1
		if state.respawn_ticks == 0:
			_finish(state, tuning, stats, world, track)
		return true
	# En la arena no se reaparece (RF-106).
	if track.is_arena():
		return false
	if input.respawn or state.position.y < track.fall_height:
		begin(state, VehicleState.RespawnCause.MANUAL if input.respawn
				else VehicleState.RespawnCause.FALL, track)
		return true
	# La nave flota: no cae de la pista.
	if state.category != VehicleState.Category.SPACE \
			and state.position.y < track.point_at(state.track_offset).y - track.fall_depth:
		state.falling = true
	return false


## Tras mover el vehículo: quien venía cayendo se destruye al golpear el suelo u otra cosa.
static func update_crash(state: VehicleState, track: TrackDefinition) -> void:
	if not state.falling or not (state.grounded or state.linear_velocity.y > -CRASH_SPEED):
		return
	state.integrity = 0
	state.grounded = false
	state.bounce_ticks = 0
	begin(state, VehicleState.RespawnCause.FALL, track)


static func begin(state: VehicleState, cause: VehicleState.RespawnCause,
		track: TrackDefinition) -> void:
	state.respawn_ticks = TICKS
	state.respawn_cause = cause
	state.falling = false
	if cause == VehicleState.RespawnCause.WRECK:
		state.respawn_offset = state.track_offset
	elif state.checkpoints_passed > 0:
		state.respawn_offset = track.checkpoints[
				(state.checkpoints_passed - 1) % track.checkpoints.size()]
	else:
		state.respawn_offset = fposmod(track.checkpoints[0] - BEFORE_LINE, track.length())
	# Reaparecer no conserva lo ganado al acortar camino.
	if state.must_return and track.offset_delta(state.exit_offset, state.respawn_offset) > 0.0:
		state.respawn_offset = state.exit_offset
	if state.must_return or cause != VehicleState.RespawnCause.WRECK:
		state.checkpoint_missed = false
	state.clear_exit()
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	state.knock_velocity = Vector3.ZERO
	Stagger.clear(state)
	state.tilt_ticks = 0
	state.smoke_ticks = 0
	state.gun_ticks = 0
	state.flare_ticks = 0
	state.strike_ticks = 0
	state.drift_ticks = 0
	state.dash_ticks = 0
	state.turbo_ticks = 0
	state.stuck_ticks = 0


## Cuenta los pasos en que se pide avanzar y el vehículo no se desplaza.
static func update_stuck(state: VehicleState, input: VehicleInput,
		track: TrackDefinition) -> void:
	if track.is_arena() or state.respawn_ticks > 0 or (input.throttle <= 0.5 and input.brake <= 0.5):
		state.stuck_ticks = 0
		return
	if state.stuck_ticks == 0:
		state.stuck_anchor = state.position
	state.stuck_ticks += 1
	if state.stuck_ticks <= STUCK_TICKS:
		return
	state.stuck_ticks = 0
	if state.position.distance_to(state.stuck_anchor) < STUCK_DISTANCE:
		begin(state, VehicleState.RespawnCause.STUCK, track)


static func _finish(state: VehicleState, tuning: VehicleTuning, stats: VehicleStats,
		world: SimWorld, track: TrackDefinition) -> void:
	# Desarmado o destruido al caer: vuelve sin daño.
	if state.respawn_cause == VehicleState.RespawnCause.WRECK or state.integrity <= 0:
		state.integrity = VehicleState.MAX_INTEGRITY
	var air: bool = tuning.category == VehicleState.Category.AIR
	var height: float = 0.0
	if tuning.category != VehicleState.Category.GROUND:
		# Conserva la altura, sin pasar de la mayor de salida: más arriba puede haber un techo.
		state.flight_height = clampf(state.flight_height, tuning.min_height,
				tuning.spawn_heights[-1])
		height = state.flight_height
	# Cuatro carriles y dos filas según el id, para no superponer vehículos.
	var lane: float = (state.id % 4 - 1.5) * (AIR_LANE_SPACING if air else LANE_SPACING)
	var offset: float = fposmod(state.respawn_offset
			- (state.id >> 2) * ROW_SPACING, track.length())
	# Tras un punto de control la segunda fila va por delante, para no quedar detrás de él.
	if state.checkpoints_passed > 0 \
			and state.respawn_cause != VehicleState.RespawnCause.WRECK:
		offset = fposmod(state.respawn_offset + (state.id >> 2) * ROW_SPACING, track.length())
	var chosen: Vector3 = track.point_at(offset) + Vector3.UP * height
	for lateral: float in [lane, -lane, 0.0]:
		var point: Vector3 = track.point_at(offset) + track.side_at(offset) * lateral \
				+ Vector3.UP * height
		if _is_valid(point, tuning, world):
			chosen = point
			break
	VehicleMotion.place(state, chosen, track.direction_at(offset), tuning, stats, world)
	state.track_offset = offset


static func _is_valid(point: Vector3, tuning: VehicleTuning, world: SimWorld) -> bool:
	var center: Vector3 = point
	if tuning.category == VehicleState.Category.GROUND:
		var ground: SimHit = world.raycast(point + Vector3.UP * VehicleMotion.PROBE_UP,
				point + Vector3.DOWN * 4.0)
		if not ground.hit or ground.normal.y <= VehicleMotion.FLOOR_NORMAL_Y:
			return false
		center = ground.position + Vector3.UP * tuning.ride_height
	return not world.overlap_sphere(center, tuning.collision_radius).hit
