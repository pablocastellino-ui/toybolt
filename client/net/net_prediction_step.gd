class_name NetPredictionStep
extends RefCounted
## Un paso predicho de un vehículo, con las mismas funciones que usa el servidor.

## Los rivales se simulan como mucho esto por delante del último estado (200 ms);
## después solo avanzan con su última velocidad.
const RIVAL_HORIZON: int = 12


static func move_own(vehicle: VehicleState, input: VehicleInput, config: RaceConfig,
		world: SimWorld, track: TrackDefinition) -> VehicleInput:
	var applied: VehicleInput = input
	if vehicle.is_finished():
		applied = PathFollower.drive(vehicle, config.tuning_for(vehicle.category),
				config.participants[vehicle.id].stats, track)
		applied.sanitize()
	VehicleStep.step(vehicle, applied, config, world, track)
	return applied


## ahead es cuántos pasos hay desde el último estado del servidor.
static func move_rival(vehicle: VehicleState, input: VehicleInput, ahead: int,
		config: RaceConfig, world: SimWorld, track: TrackDefinition) -> void:
	# El punto de reaparición no viaja: hasta que el servidor lo mueva, queda quieto.
	if vehicle.respawn_ticks > 0:
		vehicle.respawn_ticks = maxi(1, vehicle.respawn_ticks - 1)
		return
	if ahead > RIVAL_HORIZON:
		VehicleMotion.move(vehicle, vehicle.linear_velocity * SimClock.TICK_DELTA,
				config.tuning_for(vehicle.category).collision_radius, world)
		return
	move_own(vehicle, input, config, world, track)


## Estado de un rival listo para simular: completa lo que no viaja.
static func prepare_rival(server: VehicleState, input: VehicleInput,
		config: RaceConfig) -> VehicleState:
	var vehicle: VehicleState = server.duplicate_state()
	if vehicle.slow_ticks > 0:
		for def: PowerupDef in config.powerups:
			if def.type == PowerupDef.Type.TRAP and def.allows(vehicle.category):
				vehicle.slow_factor = def.speed_factor
	if input.drift and vehicle.grounded:
		vehicle.drift_ticks = 1
	return vehicle


static func rival_input(input: VehicleInput) -> VehicleInput:
	var result: VehicleInput = NetInputCodec.copy(input)
	result.use_powerup = false
	result.respawn = false
	return result


## Choques entre los vehículos de la lista (índice igual a id). Los que no están
## cerca de focus no se tocan. Sin daño: eso lo decide solo el servidor.
static func collide(vehicles: Array[VehicleState], focus: int, config: RaceConfig,
		world: SimWorld, tick: int, apply_all: bool) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	var temp := RaceState.new()
	temp.tick = tick
	if apply_all:
		temp.vehicles = vehicles
		VehicleCollisions.resolve(temp, config, world, events)
		return events
	var near: bool = false
	# Los lejanos se sustituyen por uno inactivo: no hace falta copiarlos.
	var away := VehicleState.new()
	away.respawn_ticks = 1
	for vehicle: VehicleState in vehicles:
		if vehicle.id == focus:
			temp.vehicles.append(vehicle)
		elif VehicleCollisions.near(vehicles[focus], vehicle, config):
			near = true
			temp.vehicles.append(vehicle.duplicate_state())
		else:
			temp.vehicles.append(away)
	if near:
		VehicleCollisions.resolve(temp, config, world, events)
	return events
