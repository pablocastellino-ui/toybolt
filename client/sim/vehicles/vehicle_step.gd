class_name VehicleStep
extends RefCounted
## Movimiento de un vehículo en un paso: contadores, perfil y atascos. Lo usan la
## carrera y la predicción del cliente, para que ambas repitan lo mismo.


static func step(vehicle: VehicleState, input: VehicleInput, config: RaceConfig,
		world: SimWorld, track: TrackDefinition) -> void:
	if vehicle.is_eliminated():
		return
	vehicle.immunity_ticks = maxi(0, vehicle.immunity_ticks - 1)
	vehicle.armor_ticks = maxi(0, vehicle.armor_ticks - 1)
	vehicle.slow_ticks = maxi(0, vehicle.slow_ticks - 1)
	vehicle.bump_ticks = maxi(0, vehicle.bump_ticks - 1)
	vehicle.flare_ticks = maxi(0, vehicle.flare_ticks - 1)
	vehicle.strike_ticks = maxi(0, vehicle.strike_ticks - 1)
	vehicle.dash_ticks -= signi(vehicle.dash_ticks)
	Stagger.advance(vehicle)
	Tilt.advance(vehicle)
	var stats: VehicleStats = config.participants[vehicle.id].stats
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	if vehicle.category == VehicleState.Category.AIR:
		AirProfile.step(vehicle, input, tuning, stats, world, track, SimClock.TICK_DELTA)
	elif vehicle.category == VehicleState.Category.SPACE:
		SpaceProfile.step(vehicle, input, tuning, stats, world, track, SimClock.TICK_DELTA)
	else:
		GroundProfile.step(vehicle, input, tuning, stats, world, track, SimClock.TICK_DELTA)
	if track.is_arena():
		ArenaBounds.hold(vehicle, track.arena)
	Respawn.update_crash(vehicle, track)
	Respawn.update_stuck(vehicle, input, track)
