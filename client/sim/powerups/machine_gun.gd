class_name MachineGun
extends RefCounted
## Ametralladora (RF-94): disparos cortos y rectos, repartidos entre los dos rivales más
## cercanos. Los disparos son MissileState sin objetivo.

const TARGETS: int = 2
const LAUNCH_DISTANCE: float = 2.0
const BODY_RADIUS: float = 0.2
const HIT_DISTANCE: float = 1.7
## Contra una nave, que se desliza y cambia de altura y de rumbo mientras el disparo viaja.
const SHIP_HIT_SCALE: float = 1.6
## Altura de la boca sobre un auto: a ras, la bala tocaría cualquier desnivel del piso.
const MUZZLE_HEIGHT: float = 0.5
## Con más proyectiles no se dispara: el estado de red no los llevaría a todos.
const MAX_LIVE: int = 28


static func start(vehicle: VehicleState, def: PowerupDef) -> void:
	vehicle.gun_ticks = def.emit_ticks


## Hace el disparo que toque en este paso, alternando entre los objetivos.
static func emit(state: RaceState, config: RaceConfig, vehicle: VehicleState) -> void:
	if vehicle.gun_ticks <= 0:
		return
	var index: int = config.powerup_of(PowerupDef.Kind.MACHINE_GUN)
	if index < 0 or not vehicle.is_active():
		vehicle.gun_ticks = 0
		return
	var def: PowerupDef = config.powerups[index]
	if vehicle.gun_ticks % def.emit_interval == 0 and state.missiles.size() < MAX_LIVE:
		var targets: Array[VehicleState] = targets_for(state, vehicle, def.homing_distance)
		var turn: int = floori(float(vehicle.gun_ticks) / def.emit_interval)
		_shoot(state, vehicle, index, def,
				null if targets.is_empty() else targets[turn % targets.size()])
	vehicle.gun_ticks -= 1


## Los rivales activos más cercanos dentro del alcance; el id desempata.
static func targets_for(state: RaceState, vehicle: VehicleState,
		reach: float) -> Array[VehicleState]:
	var found: Array[VehicleState] = []
	for other: VehicleState in state.vehicles:
		if other.id != vehicle.id and other.is_active() \
				and other.position.distance_to(vehicle.position) <= reach:
			found.append(other)
	found.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		var first: float = a.position.distance_squared_to(vehicle.position)
		var second: float = b.position.distance_squared_to(vehicle.position)
		return first < second if first != second else a.id < b.id)
	return found.slice(0, TARGETS)


static func _shoot(state: RaceState, vehicle: VehicleState, powerup: int, def: PowerupDef,
		target: VehicleState) -> void:
	var direction: Vector3 = -Basis(vehicle.rotation).z
	var muzzle: Vector3 = Vector3.UP * MUZZLE_HEIGHT \
			if vehicle.category == VehicleState.Category.GROUND else Vector3.ZERO
	if target != null:
		# Apunta adonde va a estar: el disparo no corrige después.
		var time: float = target.position.distance_to(vehicle.position) / def.speed
		for step: int in 2:
			time = (target.position + target.linear_velocity * time) \
					.distance_to(vehicle.position) / def.speed
		# Sale adelantado y ya avanza en este paso, con el rival todavía quieto: sin descontarlo
		# pasaría por delante de quien va rápido.
		time = maxf(0.0, time - LAUNCH_DISTANCE / def.speed - SimClock.TICK_DELTA)
		var aim: Vector3 = target.position + target.linear_velocity * time - vehicle.position
		if aim.length_squared() > 0.01:
			direction = aim.normalized()
	var shot := MissileState.new()
	shot.id = state.next_missile_id
	state.next_missile_id += 1
	shot.owner_id = vehicle.id
	shot.powerup = powerup
	shot.direction = direction
	shot.position = vehicle.position + muzzle + direction * LAUNCH_DISTANCE
	shot.track_offset = vehicle.track_offset
	shot.hugs_ground = false
	shot.life_ticks = def.duration_ticks
	state.missiles.append(shot)


## Avanza un disparo. Devuelve false cuando desaparece.
static func advance(state: RaceState, def: PowerupDef, track: TrackDefinition,
		world: SimWorld, shot: MissileState, events: Array[RaceEvent]) -> bool:
	shot.life_ticks -= 1
	if shot.life_ticks < 0:
		return false
	var from: Vector3 = shot.position
	var motion: Vector3 = shot.direction * def.speed * SimClock.TICK_DELTA
	if world.sweep_sphere(from, motion, BODY_RADIUS, SimWorld.SOLID_MASK).hit:
		return false
	shot.position += motion
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == shot.owner_id or not vehicle.is_active():
			continue
		var closest: Vector3 = Missiles.pass_point(vehicle, from, shot.position)
		var reach: float = HIT_DISTANCE
		if vehicle.category == VehicleState.Category.SPACE:
			reach *= SHIP_HIT_SCALE
		if closest.distance_to(vehicle.position) < reach:
			Damage.apply_light_hit(state, track, vehicle, def.damage, shot.owner_id, def.id,
					events, shot.direction)
			return false
	return true
