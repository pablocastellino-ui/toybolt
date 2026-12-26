extends RefCounted
## Lo elegido en la preparación de carrera.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const ARCHETYPE_NAMES: Dictionary[String, String] = {
	"balanced": "Equilibrado", "light": "Ligero", "agile": "Ágil", "heavy": "Pesado",
}
const COLOR_NAMES: Array[String] = [
	"Rojo", "Azul", "Amarillo", "Verde", "Naranja", "Violeta", "Turquesa", "Blanco",
]

var track_id: String = TrackRegistry.DEFAULT
var category: VehicleState.Category = VehicleState.Category.GROUND
var archetype: int = 0
var bots: int = 7
var paint: int = 0
var autopilot: bool = false
var race_seed: int = 0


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
	# Margen amplio: la carrera termina por llegada o por la cuenta tras el primero.
	config.max_ticks = SimClock.seconds_to_ticks(600.0)
	return config
