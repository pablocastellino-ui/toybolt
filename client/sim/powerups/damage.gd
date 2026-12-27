class_name Damage
extends RefCounted
## Punto único de entrada de los impactos (RF-19).

const IMMUNITY_TICKS: int = 120
const HIT_SPEED_FACTOR: float = 0.5
## Fuerza de la desestabilización de un golpe chico respecto de la de un misil, en %.
const LIGHT_STAGGER: int = 35
## Velocidad de cierre a partir de la cual un choque daña (RF-87).
const BUMP_SPEED: float = 12.0
const BUMP_PER_SPEED: float = 0.5
const BUMP_MIN: float = 2.0
const BUMP_MAX: float = 15.0
const BUMP_VICTIM_MAX: int = 20
const BUMP_TICKS: int = 30


## La burbuja se gasta y devuelve true si absorbe el efecto.
static func absorb(state: RaceState, vehicle: VehicleState, source_id: int,
		powerup: StringName, events: Array[RaceEvent]) -> bool:
	if vehicle.bubble_ticks <= 0:
		return false
	vehicle.bubble_ticks = 0
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT_ABSORBED, vehicle.id,
			vehicle.position, 0, source_id, powerup))
	return true


## share es la parte del golpe que recibe la víctima (0,5 entre iguales); 0 si no daña.
static func bump_damage(closing: float, share: float) -> int:
	if closing <= BUMP_SPEED:
		return 0
	var base: float = clampf((closing - BUMP_SPEED) * BUMP_PER_SPEED, BUMP_MIN, BUMP_MAX)
	return mini(BUMP_VICTIM_MAX, roundi(base * 2.0 * share))


## Daño por choque: no da ni gasta inmunidad de powerup, y la burbuja no se consume.
static func apply_bump(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, other_id: int, point: Vector3, events: Array[RaceEvent]) -> void:
	if damage <= 0 or not vehicle.is_active() or vehicle.bump_ticks > 0 \
			or vehicle.immunity_ticks > 0 or vehicle.bubble_ticks > 0:
		return
	vehicle.integrity = maxi(0, vehicle.integrity - damage)
	vehicle.bump_ticks = BUMP_TICKS
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.BUMP_DAMAGE, vehicle.id,
			point, damage, other_id))
	if vehicle.integrity == 0:
		Respawn.begin(vehicle, VehicleState.RespawnCause.WRECK, track)
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id,
				vehicle.position, 0, other_id))
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RESPAWN_STARTED, vehicle.id,
				vehicle.position, VehicleState.RespawnCause.WRECK, other_id))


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
	_report_hit(state, track, vehicle, damage, source_id, powerup, events)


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
	_report_hit(state, track, vehicle, damage, source_id, powerup, events)


static func _report_hit(state: RaceState, track: TrackDefinition, vehicle: VehicleState,
		damage: int, source_id: int, powerup: StringName, events: Array[RaceEvent]) -> void:
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.HIT, vehicle.id,
			vehicle.position, damage, source_id, powerup))
	if vehicle.integrity == 0:
		Respawn.begin(vehicle, VehicleState.RespawnCause.WRECK, track)
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id,
				vehicle.position, 0, source_id, powerup))
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RESPAWN_STARTED, vehicle.id,
				vehicle.position, VehicleState.RespawnCause.WRECK))
