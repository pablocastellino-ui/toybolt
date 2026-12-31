class_name Battle
extends RefCounted
## Reglas de la batalla todos contra todos (RF-103 a RF-107): eliminación, puesto y final.


## Vehículos que siguen en pie.
static func alive(state: RaceState) -> int:
	var count: int = 0
	for vehicle: VehicleState in state.vehicles:
		count += int(not vehicle.is_eliminated())
	return count


## Saca al vehículo de la batalla, sin reaparición. Cuenta el desarme a source_id si es otro.
## Lo que ya lanzó o dejó puesto sigue.
static func eliminate(state: RaceState, vehicle: VehicleState, source_id: int = -1) -> void:
	if vehicle.is_eliminated():
		return
	if source_id >= 0 and source_id != vehicle.id:
		state.vehicles[source_id].kills += 1
	vehicle.eliminated_tick = state.tick
	vehicle.integrity = 0
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.knock_velocity = Vector3.ZERO
	vehicle.cruise_speed = 0.0
	vehicle.grounded = false
	vehicle.inventory.clear()
	Stagger.clear(vehicle)
	vehicle.immunity_ticks = 0
	vehicle.armor_ticks = 0
	vehicle.slow_ticks = 0
	vehicle.tilt_ticks = 0
	vehicle.smoke_ticks = 0
	vehicle.gun_ticks = 0
	vehicle.flare_ticks = 0
	vehicle.strike_ticks = 0
	vehicle.turbo_ticks = 0
	vehicle.drift_ticks = 0
	vehicle.dash_ticks = 0
	vehicle.bounce_ticks = 0
	vehicle.stuck_ticks = 0


## Quien haya caído fuera del mundo queda eliminado sin atacante.
static func drop_fallen(state: RaceState, track: TrackDefinition,
		events: Array[RaceEvent]) -> void:
	for vehicle: VehicleState in state.vehicles:
		if not vehicle.is_eliminated() and vehicle.position.y < track.fall_height:
			eliminate(state, vehicle)
			events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id,
					vehicle.position))


## Puesto (RF-104): en pie primero, por desarmes y menos daño; después los eliminados, el más
## reciente mejor. El id desempata.
static func rank(state: RaceState) -> void:
	var order: Array[VehicleState] = state.vehicles.duplicate()
	order.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		if a.is_eliminated() != b.is_eliminated():
			return b.is_eliminated()
		if a.eliminated_tick != b.eliminated_tick:
			return a.eliminated_tick > b.eliminated_tick
		if a.kills != b.kills:
			return a.kills > b.kills
		if a.integrity != b.integrity:
			return a.integrity > b.integrity
		return a.id < b.id)
	for index: int in order.size():
		order[index].race_position = index + 1
