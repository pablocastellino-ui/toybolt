class_name Spring
extends RefCounted
## Resorte: el auto salta, el avión sube un nivel y la nave salta y vuelve a su altura.
## Los misiles que lo seguían de cerca lo pierden.

## Impulso del resorte en la nave respecto del auto: con la flotación tirando hacia
## abajo, sube unas 6 u.
const SPACE_BOOST: float = 2.0


static func use(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		def: PowerupDef) -> void:
	if vehicle.category == VehicleState.Category.AIR:
		vehicle.flight_level = mini(vehicle.flight_level + 1,
				config.air_tuning.flight_levels.size() - 1)
		vehicle.knock_velocity.y += def.speed
	elif vehicle.category == VehicleState.Category.SPACE:
		vehicle.knock_velocity.y += def.speed * SPACE_BOOST
	elif not vehicle.falling:
		# A quien ya cae fuera de la pista, frenar la caída lo destruiría en el aire.
		vehicle.linear_velocity.y = def.speed
		# Ya en el aire para la suspensión, que si no lo pegaría al piso.
		vehicle.grounded = false
		vehicle.air_ticks = 1
		vehicle.bounce_ticks = 0
		vehicle.tilt_ticks = 0
	for missile: MissileState in state.missiles:
		if missile.target_id == vehicle.id \
				and missile.position.distance_to(vehicle.position) < def.homing_distance:
			missile.target_id = -1
			missile.deflected = true
			if missile.hugs_ground:
				missile.direction = Vector3(missile.direction.x, 0.0, missile.direction.z) \
						.normalized()
