class_name Mines
extends RefCounted
## Minas: cuatro en zigzag detrás. Explotan cuando un vehículo se acerca y dañan a todos
## menos a su dueño (RF-100). Son HazardPatch; en el aire quedan suspendidas.

## Lateral y distancia hacia atrás de cada una.
const SPOTS: Array[Vector2] = [Vector2(-4.5, 5), Vector2(-1.5, 9), Vector2(1.5, 5),
		Vector2(4.5, 9)]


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
		Hazards.drop_at(state, config, world, vehicle, powerup,
				vehicle.position + right * spot.x + back * spot.y, true)


## Si el vehículo la hace explotar. El inmune no la gasta, y el dueño no la activa nunca.
static func triggers(patch: HazardPatch, vehicle: VehicleState, def: PowerupDef) -> bool:
	return vehicle.is_active() and vehicle.immunity_ticks == 0 \
			and vehicle.id != patch.owner_id \
			and vehicle.closest_on_step(patch.position).distance_to(patch.position) <= def.radius
