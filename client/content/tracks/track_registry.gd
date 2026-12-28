extends RefCounted
## Pistas disponibles: tres recorridos por ambiente. Para agregar un ambiente, su nombre
## visible en ENVIRONMENTS y sus tres escenas (docs/flujo-escenarios.md).

## Pista con la que arranca el juego y las herramientas.
const DEFAULT: String = "kitchen"
## Pista de desarrollo: no se ofrece en la carrera de un jugador.
const TEST: String = "test_track"
## Ambientes con su nombre visible, en el orden de los menús.
const ENVIRONMENTS: Dictionary[String, String] = {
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
}
## Recorridos de cada ambiente. El primero lleva el id del ambiente; los otros agregan _2 y _3.
const LAYOUTS: int = 3
## La Cocina se arma por código (content/tracks/kitchen) y tiene uno solo.
const SINGLE: Array[String] = ["kitchen", TEST]


static func scene(id: String) -> PackedScene:
	if id == TEST:
		return load("res://content/tracks/test_track.tscn") as PackedScene
	return load("res://content/tracks/%s/%s.tscn" % [id, id]) as PackedScene


static func has(id: String) -> bool:
	return ids().has(id)


static func environment(id: String) -> String:
	return id.trim_suffix("_2").trim_suffix("_3")


## Número de recorrido dentro de su ambiente, desde 0.
static func layout(id: String) -> int:
	return layouts(environment(id)).find(id)


static func layouts(environment_id: String) -> Array[String]:
	var result: Array[String] = [environment_id]
	if not SINGLE.has(environment_id):
		for number: int in range(2, LAYOUTS + 1):
			result.append("%s_%d" % [environment_id, number])
	return result


static func title(id: String) -> String:
	if id == TEST:
		return "Pista de prueba"
	if not has(id):
		return id
	var place: String = ENVIRONMENTS[environment(id)]
	return place if SINGLE.has(id) else "%s, recorrido %d" % [place, layout(id) + 1]


static func ids() -> Array[String]:
	var result: Array[String] = playable()
	result.append(TEST)
	return result


static func titles() -> Array[String]:
	var result: Array[String] = []
	result.assign(ids().map(title))
	return result


## Las de juego, sin la de prueba.
static func playable() -> Array[String]:
	var result: Array[String] = []
	for environment_id: String in ENVIRONMENTS:
		result.append_array(layouts(environment_id))
	return result
