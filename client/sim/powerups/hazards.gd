class_name Hazards
extends RefCounted
## Lo que queda puesto en el escenario: charcos de napalm, nubes de humo y minas.

const DROP_DISTANCE: float = 5.0
## Las que lleva un mensaje de red; al pasarse se quita la más vieja.
const MAX_PATCHES: int = 64
## Parte de la distancia al muro a la que queda una mina.
const WALL_SHARE: float = 0.8


static func drop(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState, powerup: int) -> void:
	var back: Vector3 = Basis(vehicle.rotation).z
	drop_at(state, config, world, vehicle, powerup, vehicle.position + back * DROP_DISTANCE)


## Deja una trampa en el punto. Con scattered (minas), la que daría contra un muro queda
## repartida junto a él, y un auto no la suelta donde no hay suelo.
static func drop_at(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState, powerup: int, point: Vector3, scattered: bool = false) -> void:
	var patch := HazardPatch.new()
	patch.owner_id = vehicle.id
	patch.powerup = powerup
	# Contra un muro la mancha queda del lado del vehículo.
	var wall: SimHit = world.raycast(vehicle.position, point, SimWorld.SOLID_MASK)
	if wall.hit:
		point = vehicle.position.lerp(wall.position, WALL_SHARE) if scattered \
				else vehicle.position
	if vehicle.category == VehicleState.Category.GROUND:
		var ground: SimHit = world.raycast(point + Vector3.UP, point + Vector3.DOWN * 8.0)
		if ground.hit:
			point = ground.position + Vector3.UP * config.ground_tuning.ride_height
		elif scattered:
			return
	patch.position = point
	if state.hazards.size() >= MAX_PATCHES:
		state.hazards.remove_at(0)
	state.hazards.append(patch)


## El daño del napalm y las minas solo lo resuelve la carrera, que pasa track y world: la
## predicción del cliente no los pasa.
static func step(state: RaceState, config: RaceConfig, events: Array[RaceEvent],
		track: TrackDefinition = null, world: SimWorld = null) -> void:
	var index: int = 0
	while index < state.hazards.size():
		var patch: HazardPatch = state.hazards[index]
		patch.age_ticks += 1
		if patch.age_ticks > config.powerups[patch.powerup].duration_ticks:
			state.hazards.remove_at(index)
		else:
			index += 1
	index = 0
	while index < state.hazards.size():
		var patch: HazardPatch = state.hazards[index]
		var def: PowerupDef = config.powerups[patch.powerup]
		if def.kind == PowerupDef.Kind.MINES:
			if track != null and world != null and _triggered(state, patch, def):
				state.hazards.remove_at(index)
				Damage.explode(state, track, world, patch.position, def.blast_radius,
						def.blast_damage, patch.owner_id, def.id, events)
				continue
		else:
			_affect(state, patch, def, events, track)
		index += 1


static func _triggered(state: RaceState, mine: HazardPatch, def: PowerupDef) -> bool:
	for vehicle: VehicleState in state.vehicles:
		if Mines.triggers(mine, vehicle, def):
			return true
	return false


static func _affect(state: RaceState, patch: HazardPatch, def: PowerupDef,
		events: Array[RaceEvent], track: TrackDefinition) -> void:
	for vehicle: VehicleState in state.vehicles:
		var bit: int = 1 << vehicle.id
		if not vehicle.is_active() or patch.affected & bit != 0 \
				or (vehicle.id == patch.owner_id and patch.age_ticks <= def.owner_safe_ticks) \
				or vehicle.closest_on_step(patch.position).distance_to(patch.position) > def.radius:
			continue
		patch.affected |= bit
		if def.kind == PowerupDef.Kind.SMOKE_SCREEN:
			SmokeScreen.mark(state, patch, bit)
		_slow(state, vehicle, patch.owner_id, def, events, track)


static func _slow(state: RaceState, vehicle: VehicleState, owner_id: int, def: PowerupDef,
		events: Array[RaceEvent], track: TrackDefinition) -> void:
	if Damage.absorb(state, vehicle, owner_id, def.id, events):
		return
	# Una segunda mancha renueva el efecto sin acumularlo. Sobre una ralentización más
	# débil (el pulso) sí recorta; de las dos queda el factor más fuerte.
	var current: float = vehicle.slow_factor if vehicle.slow_ticks > 0 else 1.0
	if def.speed_factor < current:
		vehicle.linear_velocity *= def.speed_factor
		vehicle.cruise_speed *= def.speed_factor
	vehicle.slow_ticks = def.effect_ticks
	vehicle.slow_factor = minf(current, def.speed_factor)
	# El daño no deja inmunidad nueva.
	var damage: int = 0
	if track != null and vehicle.immunity_ticks == 0:
		damage = def.damage
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	if track == null:
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
				vehicle.position, 0, owner_id, def.id))
		return
	Damage.report_hit(state, track, vehicle, damage, owner_id, def.id, events)
