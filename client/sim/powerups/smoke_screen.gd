class_name SmokeScreen
extends RefCounted
## Estela de humo de los aviones (RF-93): una fila de nubes que ralentiza a quien la cruza.
## Las nubes son HazardPatch, igual que el napalm de los autos.


static func start(vehicle: VehicleState, def: PowerupDef) -> void:
	vehicle.smoke_ticks = def.emit_ticks


## Suelta la nube que toque en este paso.
static func emit(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState) -> void:
	if vehicle.smoke_ticks <= 0:
		return
	var index: int = config.powerup_of(PowerupDef.Kind.SMOKE_SCREEN)
	if index < 0 or not vehicle.is_active():
		vehicle.smoke_ticks = 0
		return
	var def: PowerupDef = config.powerups[index]
	if vehicle.smoke_ticks % def.emit_interval == 0:
		Hazards.drop(state, config, world, vehicle, index)
		_share(state, state.hazards[-1], def.emit_interval)
	vehicle.smoke_ticks -= 1


## Toda la estela afecta una sola vez a cada vehículo.
static func mark(state: RaceState, patch: HazardPatch, bit: int) -> void:
	for other: HazardPatch in state.hazards:
		if other.owner_id == patch.owner_id and other.powerup == patch.powerup:
			other.affected |= bit


# La nube nueva hereda a quiénes ya afectó la anterior de la misma estela.
static func _share(state: RaceState, patch: HazardPatch, interval: int) -> void:
	for other: HazardPatch in state.hazards:
		if other != patch and other.owner_id == patch.owner_id \
				and other.powerup == patch.powerup and other.age_ticks <= interval + 1:
			patch.affected |= other.affected
