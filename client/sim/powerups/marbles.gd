class_name Marbles
extends RefCounted
## Canicas: un puñado esparcido detrás que desestabiliza sin frenar ni dañar. Son GluePatch.

## Lateral y distancia hacia atrás de cada una: dos filas en zigzag.
const SPOTS: Array[Vector2] = [Vector2(-5, 5), Vector2(-3, 8), Vector2(-1, 5), Vector2(1, 8),
		Vector2(3, 5), Vector2(5, 8)]


static func drop(state: RaceState, config: RaceConfig, world: SimWorld,
		vehicle: VehicleState, powerup: int) -> void:
	var basis := Basis(vehicle.rotation)
	var right: Vector3 = basis.x
	var back: Vector3 = basis.z
	# El alabeo y el cabeceo del avión o la nave no las reparten en altura.
	if vehicle.category != VehicleState.Category.GROUND:
		back = Vector3(back.x, 0.0, back.z).normalized()
		right = Vector3.UP.cross(back)
	for spot: Vector2 in SPOTS:
		Glue.drop_at(state, config, world, vehicle, powerup,
				vehicle.position + right * spot.x + back * spot.y, true)


## Un vehículo que toca una canica. Cada puñado lo afecta una sola vez.
static func touch(state: RaceState, patch: GluePatch, vehicle: VehicleState, def: PowerupDef,
		events: Array[RaceEvent]) -> void:
	# Ya desestabilizado o inmune no cuenta: las canicas siguen activas para él.
	if vehicle.immunity_ticks > 0 or vehicle.stagger_ticks != 0:
		return
	var bit: int = 1 << vehicle.id
	for other: GluePatch in state.glues:
		if other.owner_id == patch.owner_id and other.powerup == patch.powerup \
				and other.age_ticks == patch.age_ticks:
			other.affected |= bit
	patch.affected |= bit
	if Damage.absorb(state, vehicle, patch.owner_id, def.id, events):
		return
	Stagger.begin(vehicle, vehicle.position - patch.position)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
			vehicle.position, 0, patch.owner_id, def.id))
