class_name Glue
extends RefCounted
## Pegamento: se deja detrás y ralentiza a quien lo atraviesa.

const DROP_DISTANCE: float = 5.0
## Las que lleva un mensaje de red; al pasarse se quita la más vieja.
const MAX_PATCHES: int = 64


static func drop(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState, powerup: int) -> void:
	var patch := GluePatch.new()
	patch.owner_id = vehicle.id
	patch.powerup = powerup
	var back: Vector3 = Basis(vehicle.rotation).z
	var point: Vector3 = vehicle.position + back * DROP_DISTANCE
	# Contra un muro la mancha queda del lado del vehículo.
	var wall: SimHit = world.raycast(vehicle.position, point)
	if wall.hit:
		point = vehicle.position
	if vehicle.category == VehicleState.Category.GROUND:
		var ground: SimHit = world.raycast(point + Vector3.UP, point + Vector3.DOWN * 8.0)
		if ground.hit:
			point = ground.position + Vector3.UP * config.ground_tuning.ride_height
	patch.position = point
	if state.glues.size() >= MAX_PATCHES:
		state.glues.remove_at(0)
	state.glues.append(patch)


static func step(state: RaceState, config: RaceConfig, events: Array[RaceEvent]) -> void:
	var index: int = 0
	while index < state.glues.size():
		var patch: GluePatch = state.glues[index]
		var def: PowerupDef = config.powerups[patch.powerup]
		patch.age_ticks += 1
		if patch.age_ticks > def.duration_ticks:
			state.glues.remove_at(index)
			continue
		for vehicle: VehicleState in state.vehicles:
			var bit: int = 1 << vehicle.id
			if not vehicle.is_active() or patch.affected & bit != 0 \
					or (vehicle.id == patch.owner_id and patch.age_ticks <= def.owner_safe_ticks) \
					or vehicle.position.distance_to(patch.position) > def.radius:
				continue
			patch.affected |= bit
			if def.kind == PowerupDef.Kind.SMOKE_TRAIL:
				SmokeTrail.mark(state, patch, bit)
			_stick(state, vehicle, patch.owner_id, def, events)
		index += 1


static func _stick(state: RaceState, vehicle: VehicleState, owner_id: int, def: PowerupDef,
		events: Array[RaceEvent]) -> void:
	if Damage.absorb(state, vehicle, owner_id, def.id, events):
		return
	# Una segunda mancha renueva el efecto sin acumularlo.
	if vehicle.slow_ticks == 0:
		vehicle.linear_velocity *= def.speed_factor
		vehicle.cruise_speed *= def.speed_factor
	vehicle.slow_ticks = def.effect_ticks
	vehicle.slow_factor = def.speed_factor
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
			vehicle.position, 0, owner_id, def.id))
