class_name PowerupSystem
extends RefCounted
## Cápsulas, inventario y uso de powerups.

const CAPSULE_RESPAWN_TICKS: int = 240
const CAPSULE_RADIUS: float = 2.2
## Aviones y naves recogen además con este margen en altura: ya no vuelan a alturas fijas.
const FLYER_HEIGHT_SLACK: float = 1.0
const INVENTORY_SIZE: int = 2
const REPAIR_AMOUNT: int = 25
## Batalla (RF-105): lugares activos a la vez, en el suelo y en el aire.
const BATTLE_GROUND_CAPSULES: int = 48
const BATTLE_AIR_CAPSULES: int = 32
const BATTLE_REPAIR_SHARE: float = 0.1
## Pasos hasta que aparece en su lugar nuevo, y distancia buscada a los vehículos.
const BATTLE_MOVE_TICKS: int = 60
const BATTLE_CLEARANCE: float = 30.0
## Al empezar, parte ya visible y el resto escalonado dentro de estos pasos.
const BATTLE_VISIBLE_SHARE: float = 0.33
const BATTLE_STAGGER_TICKS: int = 600
## state.capsule_ticks de un lugar sin cápsula.
const VACANT: int = -1


## Deja activos solo algunos lugares de la arena; el resto queda vacante.
static func setup_battle_capsules(state: RaceState, track: TrackDefinition,
		random: RandomNumberGenerator) -> void:
	state.capsule_ticks.fill(VACANT)
	for airborne: bool in [false, true]:
		var total: int = BATTLE_AIR_CAPSULES if airborne else BATTLE_GROUND_CAPSULES
		var repairs: int = roundi(total * BATTLE_REPAIR_SHARE)
		for type: CapsuleSpot.Type in [CapsuleSpot.Type.REPAIR, CapsuleSpot.Type.POWERUP]:
			var pool := PackedInt32Array()
			for index: int in track.capsules.size():
				if track.capsules[index].airborne == airborne \
						and track.capsules[index].type == type:
					pool.append(index)
			var wanted: int = repairs if type == CapsuleSpot.Type.REPAIR else total - repairs
			for count: int in mini(wanted, pool.size()):
				var pick: int = random.randi_range(0, pool.size() - 1)
				var visible: bool = random.randf() < BATTLE_VISIBLE_SHARE
				state.capsule_ticks[pool[pick]] = 0 if visible \
						else random.randi_range(1, BATTLE_STAGGER_TICKS)
				pool.remove_at(pick)


# La recogida deja vacante su lugar y otro del mismo tipo y clase la recibe, lejos de los
# vehículos si hay sitio.
static func _move_capsule(state: RaceState, track: TrackDefinition, index: int,
		random: RandomNumberGenerator) -> void:
	var spot: CapsuleSpot = track.capsules[index]
	var vacant := PackedInt32Array()
	var clear := PackedInt32Array()
	for other: int in track.capsules.size():
		var candidate: CapsuleSpot = track.capsules[other]
		if other == index or state.capsule_ticks[other] != VACANT \
				or candidate.type != spot.type or candidate.airborne != spot.airborne:
			continue
		vacant.append(other)
		if state.vehicles.all(func(vehicle: VehicleState) -> bool:
				return vehicle.is_eliminated() \
						or vehicle.position.distance_to(candidate.position) > BATTLE_CLEARANCE):
			clear.append(other)
	var pool: PackedInt32Array = vacant if clear.is_empty() else clear
	# Sin otro lugar libre (no pasa en una arena), vuelve donde estaba.
	if pool.is_empty():
		state.capsule_ticks[index] = BATTLE_MOVE_TICKS + 1
		return
	state.capsule_ticks[index] = VACANT
	# Uno más: el descuento de este paso viene después.
	state.capsule_ticks[pool[random.randi_range(0, pool.size() - 1)]] = BATTLE_MOVE_TICKS + 1


static func collect_capsules(state: RaceState, config: RaceConfig, track: TrackDefinition,
		random: RandomNumberGenerator, events: Array[RaceEvent]) -> void:
	var ready := PackedInt32Array()
	for vehicle: VehicleState in state.vehicles:
		if vehicle.is_active():
			ready = track.capsule_grid().collect(vehicle.position, CAPSULE_RADIUS
					+ FLYER_HEIGHT_SLACK + vehicle.linear_velocity.length() * SimClock.TICK_DELTA,
					ready)
	ready.sort()
	var last: int = -1
	for index: int in ready:
		if index == last or state.capsule_ticks[index] != 0:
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
			var distance: float = reach_to(vehicle, spot.position)
			if distance < best:
				best = distance
				winner = vehicle
		if winner == null:
			continue
		if config.is_battle():
			_move_capsule(state, track, index, random)
		else:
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


## Distancia a la que el vehículo pasó de una cápsula en este paso, con el margen en altura
## de quien vuela.
static func reach_to(vehicle: VehicleState, point: Vector3) -> float:
	var apart: Vector3 = vehicle.closest_on_step(point) - point
	if vehicle.category != VehicleState.Category.GROUND:
		apart.y = signf(apart.y) * maxf(0.0, absf(apart.y) - FLYER_HEIGHT_SLACK)
	return apart.length()


static func grant(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		random: RandomNumberGenerator, events: Array[RaceEvent]) -> void:
	if vehicle.inventory.size() >= INVENTORY_SIZE or config.powerups.is_empty():
		return
	var available := PackedInt32Array()
	for def: PowerupDef in config.powerups:
		if def.allows(vehicle.category) and not available.has(def.type):
			available.append(def.type)
	# En batalla el puesto se mide entre los que siguen en pie (RF-107).
	var scaled: int = PowerupOdds.scaled_position(vehicle.race_position,
			Battle.alive(state) if config.is_battle() else state.vehicles.size())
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
		PowerupDef.Kind.GUIDED_MISSILE:
			Missiles.launch(state, config, track, vehicle, index, events, back)
		PowerupDef.Kind.CANNON:
			Cannon.launch(state, config, vehicle, index, events, back)
		PowerupDef.Kind.COUNTERMEASURES:
			vehicle.flare_ticks = def.duration_ticks
		PowerupDef.Kind.JUMP_JET:
			JumpJet.use(state, config, vehicle, def)
		PowerupDef.Kind.MINES:
			Mines.drop(state, config, world, vehicle, index)
		PowerupDef.Kind.AIRSTRIKE:
			# Las bombas las suelta la carrera (Airstrike.step).
			vehicle.strike_ticks = def.duration_ticks
		PowerupDef.Kind.ARMOR:
			vehicle.armor_ticks = def.duration_ticks
		PowerupDef.Kind.ROCKET_BOOSTER:
			vehicle.turbo_ticks = maxi(vehicle.turbo_ticks, def.duration_ticks)
		PowerupDef.Kind.NAPALM:
			Hazards.drop(state, config, world, vehicle, index)
		PowerupDef.Kind.SMOKE_SCREEN:
			SmokeScreen.start(vehicle, def)
		PowerupDef.Kind.MACHINE_GUN:
			MachineGun.start(vehicle, def)


## Lo que se sigue emitiendo después de usarlo. Va tras use().
static func emit(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState) -> void:
	SmokeScreen.emit(state, config, world, vehicle)
	MachineGun.emit(state, config, vehicle)
