class_name Damage
extends RefCounted
## Punto único de entrada de los impactos (RF-19).

const IMMUNITY_TICKS: int = 120
const HIT_SPEED_FACTOR: float = 0.5
## Fuerza de la desestabilización de un golpe chico respecto de la de un misil, en %.
const LIGHT_STAGGER: int = 35
## Altura sobre el centro de la explosión desde la que se mira si hay algo en medio.
const BLAST_EYE: float = 0.5
## Parte del daño que queda en el borde de la explosión.
const BLAST_EDGE: float = 0.4
## Velocidad de cierre a partir de la cual un choque daña (RF-87).
const BUMP_SPEED: float = 12.0
const BUMP_PER_SPEED: float = 0.5
const BUMP_MIN: float = 2.0
const BUMP_MAX: float = 15.0
const BUMP_VICTIM_MAX: int = 20
const BUMP_TICKS: int = 30


## El blindaje se gasta y devuelve true si absorbe el efecto.
static func absorb(state: RaceState, vehicle: VehicleState, source_id: int,
		powerup: StringName, events: Array[RaceEvent]) -> bool:
	if vehicle.armor_ticks <= 0:
		return false
	vehicle.armor_ticks = 0
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT_ABSORBED, vehicle.id,
			vehicle.position, 0, source_id, powerup))
	return true


## share es la parte del golpe que recibe la víctima (0,5 entre iguales); 0 si no daña.
static func bump_damage(closing: float, share: float) -> int:
	if closing <= BUMP_SPEED:
		return 0
	var base: float = clampf((closing - BUMP_SPEED) * BUMP_PER_SPEED, BUMP_MIN, BUMP_MAX)
	return mini(BUMP_VICTIM_MAX, roundi(base * 2.0 * share))


## Daño por choque: no da ni gasta inmunidad de powerup, y el blindaje no se consume.
static func apply_bump(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, other_id: int, point: Vector3, events: Array[RaceEvent]) -> void:
	if damage <= 0 or not vehicle.is_active() or vehicle.bump_ticks > 0 \
			or vehicle.immunity_ticks > 0 or vehicle.armor_ticks > 0:
		return
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	vehicle.bump_ticks = BUMP_TICKS
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.BUMP_DAMAGE, vehicle.id,
			point, damage, other_id))
	if vehicle.integrity == 0:
		_wreck(state, track, vehicle, other_id, &"", events, other_id)


## push es la dirección del impacto; si no es nula, desestabiliza (RF-92).
static func apply_hit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, source_id: int, powerup: StringName, events: Array[RaceEvent],
		push: Vector3 = Vector3.ZERO) -> void:
	if not vehicle.is_active() or vehicle.immunity_ticks > 0:
		return
	if absorb(state, vehicle, source_id, powerup, events):
		return
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	vehicle.immunity_ticks = IMMUNITY_TICKS
	vehicle.linear_velocity *= HIT_SPEED_FACTOR
	vehicle.cruise_speed *= HIT_SPEED_FACTOR
	if push != Vector3.ZERO:
		Stagger.begin(vehicle, push)
	report_hit(state, track, vehicle, damage, source_id, powerup, events)


## Golpe chico y repetible: no frena ni da inmunidad, y desestabiliza poco (RF-94).
static func apply_light_hit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, source_id: int, powerup: StringName, events: Array[RaceEvent],
		push: Vector3) -> void:
	if not vehicle.is_active() or vehicle.immunity_ticks > 0:
		return
	if absorb(state, vehicle, source_id, powerup, events):
		return
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	if vehicle.stagger_ticks == 0:
		Stagger.begin(vehicle, push, LIGHT_STAGGER)
	report_hit(state, track, vehicle, damage, source_id, powerup, events)


## Explosión (RF-100): daña a los demás vehículos dentro del radio, menos cuanto más lejos del
## centro. Una pared entre el centro y el vehículo lo protege. skip_id ya recibió el impacto.
static func explode(state: RaceState, track: TrackDefinition, world: SimWorld, center: Vector3,
		radius: float, damage: int, owner_id: int, powerup: StringName,
		events: Array[RaceEvent], skip_id: int = -1) -> void:
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.EXPLOSION, owner_id, center, 0, -1,
			powerup))
	for vehicle: VehicleState in state.vehicles:
		if vehicle.id == owner_id or vehicle.id == skip_id or not vehicle.is_active():
			continue
		var distance: float = vehicle.position.distance_to(center)
		if distance > radius \
				or world.raycast(center + Vector3.UP * BLAST_EYE, vehicle.position).hit:
			continue
		var push := Vector3(vehicle.position.x - center.x, 0.0, vehicle.position.z - center.z)
		if push.length_squared() < 0.0001:
			push = -Basis(vehicle.rotation).z
		apply_hit(state, track, vehicle, roundi(damage * lerpf(1.0, BLAST_EDGE, distance / radius)),
				owner_id, powerup, events, push.normalized())


## Anuncia el impacto y desarma al que llegó al 100 % de daño.
static func report_hit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, source_id: int, powerup: StringName, events: Array[RaceEvent]) -> void:
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
			vehicle.position, damage, source_id, powerup))
	if vehicle.integrity == 0:
		_wreck(state, track, vehicle, source_id, powerup, events)


# En la batalla el desarmado queda eliminado; en la carrera reaparece.
static func _wreck(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		source_id: int, powerup: StringName, events: Array[RaceEvent],
		respawn_other: int = -1) -> void:
	var at: Vector3 = vehicle.position
	if track.is_arena():
		Battle.eliminate(state, vehicle, source_id)
	else:
		Respawn.begin(vehicle, VehicleState.RespawnCause.WRECK, track)
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id, at, 0,
			source_id, powerup))
	if not track.is_arena():
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RESPAWN_STARTED, vehicle.id,
				vehicle.position, VehicleState.RespawnCause.WRECK, respawn_other))
