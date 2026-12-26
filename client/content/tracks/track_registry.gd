extends RefCounted
## Pistas disponibles, por identificador.

## Pista con la que arranca el juego y las herramientas.
const DEFAULT: String = "kitchen"
const SCENES: Dictionary[String, String] = {
	"kitchen": "res://content/tracks/kitchen/kitchen.tscn",
	"test_track": "res://content/tracks/test_track.tscn",
}


static func scene(id: String) -> PackedScene:
	return load(SCENES[id]) as PackedScene
