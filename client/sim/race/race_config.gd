class_name RaceConfig
extends Resource

const MIN_PARTICIPANTS: int = 1
const MAX_PARTICIPANTS: int = 8

@export var race_seed: int = 0
@export var participant_count: int = MAX_PARTICIPANTS
@export var max_ticks: int = 14400


## Devuelve los errores de configuración; vacío si es válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if participant_count < MIN_PARTICIPANTS or participant_count > MAX_PARTICIPANTS:
		errors.append("participant_count debe estar entre %d y %d" % [MIN_PARTICIPANTS, MAX_PARTICIPANTS])
	if max_ticks < 1:
		errors.append("max_ticks debe ser mayor que 0")
	return errors
