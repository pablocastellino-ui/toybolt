class_name KitchenTimer
extends RefCounted
## Reloj de cocina: ralentiza a todos los que van adelante. Lo decide solo la carrera: la
## predicción del cliente no lo aplica.


## Aplica los relojes usados entre los hechos de este paso, desde first.
static func apply_uses(state: RaceState, config: RaceConfig, events: Array[RaceEvent],
		first: int) -> void:
	var index: int = config.powerup_of(PowerupDef.Kind.KITCHEN_TIMER)
	if index < 0:
		return
	var def: PowerupDef = config.powerups[index]
	for at: int in range(first, events.size()):
		if events[at].type == RaceEvent.Type.POWERUP_USED and events[at].powerup == def.id:
			_apply(state, def, state.vehicles[events[at].vehicle_id], events)


static func _apply(state: RaceState, def: PowerupDef, user: VehicleState,
		events: Array[RaceEvent]) -> void:
	for vehicle: VehicleState in state.vehicles:
		if not vehicle.is_active() or vehicle.race_position >= user.race_position \
				or Damage.absorb(state, vehicle, user.id, def.id, events):
			continue
		# No reemplaza una ralentización más fuerte, ni recorta la velocidad de golpe.
		if vehicle.slow_ticks > 0 and vehicle.slow_factor < def.speed_factor:
			continue
		vehicle.slow_ticks = def.effect_ticks
		vehicle.slow_factor = def.speed_factor
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
				vehicle.position, 0, user.id, def.id))
