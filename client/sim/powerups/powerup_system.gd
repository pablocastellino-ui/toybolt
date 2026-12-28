class_name PowerupSystem
extends RefCounted
## Cápsulas, inventario y uso de powerups.

const CAPSULE_RESPAWN_TICKS: int = 240
const CAPSULE_RADIUS: float = 2.2
const INVENTORY_SIZE: int = 2
const REPAIR_AMOUNT: int = 25


static func collect_capsules(state: RaceState, config: RaceConfig, track: TrackDefinition,
		random: RandomNumberGenerator, events: Array[RaceEvent]) -> void:
	var ready := PackedInt32Array()
	for vehicle: VehicleState in state.vehicles:
		if vehicle.is_active():
			ready = track.capsule_grid().collect(vehicle.position, CAPSULE_RADIUS, ready)
	ready.sort()
	var last: int = -1
	for index: int in ready:
		if index == last or state.capsule_ticks[index] > 0:
			continue
		last = index
		var spot: CapsuleSpot = track.capsules[index]
		# Gana el vehículo más cercano; el id solo desempata.
		var winner: VehicleState = null
		var best: float = CAPSULE_RADIUS
		for vehicle: VehicleState in state.vehicles:
			if not vehicle.is_active() or (spot.type == CapsuleSpot.Type.REPAIR
					and vehicle.integrity >= VehicleState.MAX_INTEGRITY):
				continue
			var distance: float = vehicle.position.distance_to(spot.position)
			if distance < best:
				best = distance
				winner = vehicle
		if winner == null:
			continue
		# Uno más: el descuento de este paso viene después.
		state.capsule_ticks[index] = CAPSULE_RESPAWN_TICKS + 1
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.CAPSULE_COLLECTED, winner.id,
				spot.position, index))
		if spot.type == CapsuleSpot.Type.REPAIR:
			winner.integrity = mini(VehicleState.MAX_INTEGRITY, winner.integrity + REPAIR_AMOUNT)
		else:
			grant(state, config, winner, random, events)
	for index: int in state.capsule_ticks.size():
		if state.capsule_ticks[index] > 0:
			state.capsule_ticks[index] -= 1


static func grant(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		random: RandomNumberGenerator, events: Array[RaceEvent]) -> void:
	if vehicle.inventory.size() >= INVENTORY_SIZE or config.powerups.is_empty():
		return
	var available := PackedInt32Array()
	for def: PowerupDef in config.powerups:
		if def.allows(vehicle.category) and not available.has(def.type):
			available.append(def.type)
	var scaled: int = PowerupOdds.scaled_position(vehicle.race_position, state.vehicles.size())
	var type: int = config.powerup_odds.roll(scaled, available, random)
	if type < 0:
		return
	var choices := PackedInt32Array()
	for index: int in config.powerups.size():
		if config.powerups[index].type == type \
				and config.powerups[index].allows(vehicle.category):
			choices.append(index)
	var chosen: int = choices[random.randi_range(0, choices.size() - 1)]
	vehicle.inventory.append(chosen)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.POWERUP_GRANTED, vehicle.id,
			vehicle.position, 0, -1, config.powerups[chosen].id))


## Un uso por pulsación, empezando por el más antiguo.
static func use(state: RaceState, config: RaceConfig, track: TrackDefinition,
		world: SimWorld, vehicle: VehicleState, input: VehicleInput,
		events: Array[RaceEvent]) -> void:
	var pressed: bool = input.use_powerup and not vehicle.use_held
	vehicle.use_held = input.use_powerup
	if not pressed or not vehicle.is_active() or vehicle.inventory.is_empty():
		return
	var index: int = vehicle.inventory[0]
	vehicle.inventory.remove_at(0)
	var def: PowerupDef = config.powerups[index]
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.POWERUP_USED, vehicle.id,
			vehicle.position, 0, -1, def.id))
	var back: bool = input.aim_back and def.aims_back
	match def.kind:
		PowerupDef.Kind.CORK_MISSILE:
			Missiles.launch(state, config, track, vehicle, index, events, back)
		PowerupDef.Kind.RUBBER_BAND:
			RubberBand.launch(state, config, vehicle, index, events, back)
		PowerupDef.Kind.MAGNET:
			vehicle.magnet_ticks = def.duration_ticks
		PowerupDef.Kind.SPRING:
			Spring.use(state, config, vehicle, def)
		PowerupDef.Kind.MARBLES:
			Marbles.drop(state, config, world, vehicle, index)
		PowerupDef.Kind.GIANT:
			vehicle.giant_ticks = def.duration_ticks
		PowerupDef.Kind.BUBBLE:
			vehicle.bubble_ticks = def.duration_ticks
		PowerupDef.Kind.TURBO_CELL:
			vehicle.turbo_ticks = maxi(vehicle.turbo_ticks, def.duration_ticks)
		PowerupDef.Kind.GLUE:
			Glue.drop(state, config, world, vehicle, index)
		PowerupDef.Kind.SMOKE_TRAIL:
			SmokeTrail.start(vehicle, def)
		PowerupDef.Kind.BURST:
			Burst.start(vehicle, def)


## Lo que se sigue emitiendo después de usarlo. Va tras use().
static func emit(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState) -> void:
	SmokeTrail.emit(state, config, world, vehicle)
	Burst.emit(state, config, vehicle)
