class_name Emp
extends RefCounted
## Pulso electromagnético: ralentiza a los blancos. Lo decide solo la carrera: la predicción
## del cliente no lo aplica.


## Alcance del pulso en la batalla.
const BATTLE_REACH: float = 80.0


## Blancos: en carrera, todos los rivales que van adelante; en batalla, los que están cerca.
static func targets(state: RaceState, user: VehicleState,
		battle: bool = false) -> Array[VehicleState]:
	var found: Array[VehicleState] = []
	for other: VehicleState in state.vehicles:
		var wanted: bool = other.id != user.id \
				and other.position.distance_to(user.position) < BATTLE_REACH if battle \
				else other.race_position < user.race_position
		if other.is_active() and wanted:
			found.append(other)
	return found


## Aplica los pulsos usados entre los hechos de este paso, desde first.
static func apply_uses(state: RaceState, config: RaceConfig, events: Array[RaceEvent],
		first: int) -> void:
	var index: int = config.powerup_of(PowerupDef.Kind.EMP)
	if index < 0:
		return
	var def: PowerupDef = config.powerups[index]
	for at: int in range(first, events.size()):
		if events[at].type == RaceEvent.Type.POWERUP_USED and events[at].powerup == def.id:
			_apply(state, def, state.vehicles[events[at].vehicle_id], events,
					config.is_battle())


static func _apply(state: RaceState, def: PowerupDef, user: VehicleState,
		events: Array[RaceEvent], battle: bool) -> void:
	for vehicle: VehicleState in targets(state, user, battle):
		if Damage.absorb(state, vehicle, user.id, def.id, events):
			continue
		# No reemplaza una ralentización más fuerte, ni recorta la velocidad de golpe.
		if vehicle.slow_ticks > 0 and vehicle.slow_factor < def.speed_factor:
			continue
		vehicle.slow_ticks = def.effect_ticks
		vehicle.slow_factor = def.speed_factor
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
				vehicle.position, 0, user.id, def.id))
