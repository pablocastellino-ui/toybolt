extends RefCounted
## Pistas disponibles, por identificador. Para agregar una: su escena y su nombre visible
## (docs/flujo-escenarios.md).

## Pista con la que arranca el juego y las herramientas.
const DEFAULT: String = "kitchen"
## Pista de desarrollo: no se ofrece en la carrera de un jugador.
const TEST: String = "test_track"
const SCENES: Dictionary[String, String] = {
	"kitchen": "res://content/tracks/kitchen/kitchen.tscn",
	"backyard": "res://content/tracks/backyard/backyard.tscn",
	"bedroom": "res://content/tracks/bedroom/bedroom.tscn",
	"hospital": "res://content/tracks/hospital/hospital.tscn",
	"school": "res://content/tracks/school/school.tscn",
	"playroom": "res://content/tracks/playroom/playroom.tscn",
	"camping": "res://content/tracks/camping/camping.tscn",
	"park": "res://content/tracks/park/park.tscn",
	"sidewalk": "res://content/tracks/sidewalk/sidewalk.tscn",
	"square": "res://content/tracks/square/square.tscn",
	"farm": "res://content/tracks/farm/farm.tscn",
	"ship": "res://content/tracks/ship/ship.tscn",
	"test_track": "res://content/tracks/test_track.tscn",
}
## Nombre visible, en el orden de los menús.
const NAMES: Dictionary[String, String] = {
	"kitchen": "Cocina",
	"backyard": "Patio con jardín",
	"bedroom": "Habitación",
	"hospital": "Hospital",
	"school": "Escuela",
	"playroom": "Sala de juguetes",
	"camping": "Camping",
	"park": "Parque",
	"sidewalk": "Vereda",
	"square": "Plaza",
	"farm": "Finca",
	"ship": "Barco",
	"test_track": "Pista de prueba",
}


static func scene(id: String) -> PackedScene:
	return load(SCENES[id]) as PackedScene


static func title(id: String) -> String:
	return NAMES.get(id, id)


static func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(NAMES.keys())
	return result


static func titles() -> Array[String]:
	var result: Array[String] = []
	result.assign(NAMES.values())
	return result


## Las de juego, sin la de prueba.
static func playable() -> Array[String]:
	return ids().filter(func(id: String) -> bool: return id != TEST)
