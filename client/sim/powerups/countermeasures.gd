class_name Countermeasures
extends RefCounted
## Contramedidas: bengalas que desvían los proyectiles ajenos que se acercan. No se gastan.


## Va antes de avanzar cada proyectil.
static func deflect(state: RaceState, config: RaceConfig, missile: MissileState,
		events: Array[RaceEvent]) -> void:
	var index: int = config.powerup_of(PowerupDef.Kind.COUNTERMEASURES)
	if index < 0:
		return
	var reach: float = config.powerups[index].radius
	for vehicle: VehicleState in state.vehicles:
		if vehicle.flare_ticks <= 0 or vehicle.id == missile.owner_id or not vehicle.is_active() \
				or missile.position.distance_to(vehicle.position) >= reach:
			continue
		var toward: Vector3 = vehicle.position - missile.position
		var direction: Vector3 = missile.direction
		if missile.hugs_ground:
			toward.y = 0.0
			direction.y = 0.0
		if toward.length_squared() < 0.000001 or direction.dot(toward) <= 0.0:
			continue
		# Se invierte lo que lo acerca y se conserva el resto.
		missile.direction = direction.bounce(toward.normalized()).normalized()
		missile.target_id = -1
		missile.deflected = true
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.MISSILE_DEFLECTED, vehicle.id,
				missile.position, missile.id, missile.owner_id,
				config.powerups[missile.powerup].id))
