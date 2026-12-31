class_name RaceConfig
extends Resource

enum Mode { RACE, BATTLE }

const MIN_PARTICIPANTS: int = 1
const MAX_PARTICIPANTS: int = 16
## Duración máxima de una batalla (RF-103).
const BATTLE_SECONDS: float = 240.0

@export var mode: Mode = Mode.RACE
@export var race_seed: int = 0
@export var participants: Array[RaceParticipant] = []
@export var ground_tuning: VehicleTuning
@export var air_tuning: VehicleTuning
@export var space_tuning: VehicleTuning
@export var max_ticks: int = 14400
@export var laps: int = 3
## Terreno sorpresa (charcos, barro). Lo pone quien organiza la carrera.
@export var terrain: bool = true
@export var countdown_ticks: int = 180
## Cuenta tras la primera llegada; 0 espera a que lleguen todos.
@export var finish_countdown_ticks: int = 1800
@export var powerups: Array[PowerupDef] = []
@export var powerup_odds: PowerupOdds
@export var bot_difficulty: BotDifficulty


func is_battle() -> bool:
	return mode == Mode.BATTLE


## Batalla todos contra todos: sin vueltas, con límite de tiempo.
func use_battle() -> void:
	mode = Mode.BATTLE
	max_ticks = countdown_ticks + SimClock.seconds_to_ticks(BATTLE_SECONDS)
	finish_countdown_ticks = 0


func tuning_for(category: VehicleState.Category) -> VehicleTuning:
	match category:
		VehicleState.Category.AIR:
			return air_tuning
		VehicleState.Category.SPACE:
			return space_tuning
	return ground_tuning


## Índice del primer powerup de ese tipo; -1 si no participa.
func powerup_of(kind: PowerupDef.Kind) -> int:
	for index: int in powerups.size():
		if powerups[index].kind == kind:
			return index
	return -1


## Devuelve los errores de configuración; vacío si es válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if participants.size() < MIN_PARTICIPANTS or participants.size() > MAX_PARTICIPANTS:
		errors.append("participants debe tener entre %d y %d elementos"
				% [MIN_PARTICIPANTS, MAX_PARTICIPANTS])
	for index: int in participants.size():
		var participant: RaceParticipant = participants[index]
		if participant == null or participant.stats == null or not participant.stats.is_valid():
			errors.append("participante %d: estadísticas inválidas" % index)
			continue
		var tuning: VehicleTuning = tuning_for(participant.category)
		if tuning == null or tuning.category != participant.category:
			errors.append("participante %d: falta el ajuste de su categoría" % index)
		if participant.is_bot and bot_difficulty == null:
			errors.append("participante %d: falta la dificultad de los bots" % index)
	if is_battle() and participants.size() < 2:
		errors.append("una batalla necesita al menos 2 participantes")
	if max_ticks < 1:
		errors.append("max_ticks debe ser mayor que 0")
	if laps < 1:
		errors.append("laps debe ser mayor que 0")
	if countdown_ticks < 0 or finish_countdown_ticks < 0:
		errors.append("las cuentas no pueden ser negativas")
	if not powerups.is_empty() and powerup_odds == null:
		errors.append("falta la tabla de probabilidades")
	return errors
