class_name JumpJet
extends RefCounted
## Propulsor de salto: el auto salta, el avión sube AIR_RISE y la nave salta y vuelve a su altura.
## Los misiles que lo seguían de cerca lo pierden.

## Impulso en la nave respecto del auto: con la flotación tirando hacia
## abajo, sube unas 6 u.
const SPACE_BOOST: float = 2.45
## Lo que sube la altura buscada de un avión.
const AIR_RISE: float = 8.0


static func use(state: RaceState, config: RaceConfig, vehicle: VehicleState,
		def: PowerupDef) -> void:
	# La rapidez del salto crece con la gravedad y el control de altura de su categoría.
	var boost: float = def.speed * config.tuning_for(vehicle.category).speed_scale
	if vehicle.category == VehicleState.Category.AIR:
		vehicle.flight_height = minf(vehicle.flight_height + AIR_RISE,
				config.air_tuning.max_height)
		vehicle.knock_velocity.y += boost
	elif vehicle.category == VehicleState.Category.SPACE:
		vehicle.knock_velocity.y += boost * SPACE_BOOST
	elif not vehicle.falling:
		# A quien ya cae fuera de la pista, frenar la caída lo destruiría en el aire.
		vehicle.linear_velocity.y = boost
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
