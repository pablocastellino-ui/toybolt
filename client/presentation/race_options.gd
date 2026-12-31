extends RefCounted
## Lo elegido en la preparación de carrera.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const COLOR_NAMES: Array[String] = [
	"Rojo", "Azul", "Amarillo", "Verde", "Naranja", "Violeta", "Turquesa", "Blanco",
	"Rosa", "Lima", "Celeste", "Marrón", "Negro", "Gris", "Coral", "Oliva",
]

## Pista o arena elegida, según el modo.
var track_id: String = TrackRegistry.DEFAULT
var mode: RaceConfig.Mode = RaceConfig.Mode.RACE
var category: VehicleState.Category = VehicleState.Category.GROUND
var archetype: int = 0
var bots: int = RaceConfig.MAX_PARTICIPANTS - 1
var paint: int = 0
var autopilot: bool = false
var race_seed: int = 0
## Terreno sorpresa (charcos, barro); la Contrarreloj lo apagará.
var terrain: bool = true
## Lo elegido en el otro modo, para recuperarlo al volver.
var _other_track: String = ""


func is_battle() -> bool:
	return mode == RaceConfig.Mode.BATTLE


## Cambia de modo y de lista: cada uno recuerda su pista o su arena.
func set_mode(next: RaceConfig.Mode) -> void:
	if next == mode:
		return
	var previous: String = track_id
	mode = next
	track_id = _other_track
	_other_track = previous
	if not track_id.is_empty():
		return
	if not is_battle():
		track_id = TrackRegistry.DEFAULT
		return
	var environment_id: String = TrackRegistry.environment(previous)
	track_id = TrackRegistry.arena_of(environment_id
			if TrackRegistry.ENVIRONMENTS.has(environment_id) else TrackRegistry.DEFAULT)


## Pista o arena pedida por línea de comandos; una arena implica batalla. Falso si no existe.
func choose_track(id: String) -> bool:
	if not TrackRegistry.has(id) and not TrackRegistry.is_arena(id):
		return false
	set_mode(RaceConfig.Mode.BATTLE if TrackRegistry.is_arena(id) else RaceConfig.Mode.RACE)
	track_id = id
	return true


func participants() -> int:
	return bots + 1


## El jugador sale último de la grilla.
func player_id() -> int:
	return bots


## Color de cada participante; el número que lo acompaña es el del color.
func paint_of(id: int) -> int:
	if id == player_id():
		return paint
	return id if id < paint else id + 1


func create_config() -> RaceConfig:
	var config: RaceConfig = RaceSetup.create(participants(), category, true)
	var player: RaceParticipant = config.participants[player_id()]
	player.is_bot = false
	player.stats = RaceSetup.archetype(RaceSetup.ARCHETYPES[archetype])
	config.race_seed = race_seed
	config.terrain = terrain
	if is_battle():
		config.use_battle()
	else:
		# Margen amplio: la carrera termina por llegada o por la cuenta tras el primero.
		config.max_ticks = SimClock.seconds_to_ticks(600.0)
	return config
