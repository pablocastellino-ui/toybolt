class_name RaceEvent
extends RefCounted
## Hecho ocurrido en un paso, para efectos, sonido y avisos.

enum Type {
	RACE_STARTED,
	RACE_FINISHED,
	COUNTDOWN_ENDED,
	CHECKPOINT_PASSED, ## value: índice del punto de control.
	LAP_COMPLETED, ## value: vueltas completadas.
	CHECKPOINT_MISSED, ## value: índice del punto de control omitido.
	VEHICLE_FINISHED, ## value: puesto de llegada.
	CAPSULE_COLLECTED, ## value: índice de la cápsula.
	POWERUP_GRANTED,
	POWERUP_USED,
	MISSILE_LAUNCHED, ## other_id: objetivo o -1; value: id del misil.
	MISSILE_DESTROYED, ## value: id del misil.
	HIT, ## other_id: atacante; value: daño.
	HIT_ABSORBED, ## other_id: atacante.
	WRECKED,
	RESPAWN_STARTED, ## value: VehicleState.RespawnCause.
	RESPAWNED, ## value: VehicleState.RespawnCause.
	COLLISION, ## other_id: el otro vehículo; value: velocidad de cierre.
	BUMP_DAMAGE, ## other_id: el otro vehículo; value: daño; position: contacto.
	LANDED, ## value: velocidad de caída.
	MOVABLE_HIT, ## other_id: índice del obstáculo; value: velocidad de cierre; position: contacto.
	MISSILE_DEFLECTED, ## vehicle_id: quien lo desvió; other_id: atacante; value: id del misil.
	MISSILE_BOUNCED, ## vehicle_id: atacante; value: id del misil.
}

var tick: int
var type: Type
var vehicle_id: int
var other_id: int
var value: int
var position: Vector3
var powerup: StringName


func _init(event_tick: int, event_type: Type, event_vehicle_id: int = -1,
		event_position: Vector3 = Vector3.ZERO, event_value: int = 0,
		event_other_id: int = -1, event_powerup: StringName = &"") -> void:
	tick = event_tick
	type = event_type
	vehicle_id = event_vehicle_id
	position = event_position
	value = event_value
	other_id = event_other_id
	powerup = event_powerup
