extends RefCounted
## Obstáculos sueltos de la Cocina (RF-86). El reparto es el común (theme/track_movables.gd).

const TrackMovables: GDScript = preload("res://content/tracks/theme/track_movables.gd")

const SEED: int = 86
## Tipos de cada zona, en el orden en que se reparten.
const KINDS: Dictionary = {
	"floor": ["walnut", "cork", "matchbox", "cereal", "orange", "can", "milk"],
	"table": ["cup", "sugar", "orange", "jar", "cork"],
	"counter": ["jar", "can", "milk", "cup"],
	"bridge": ["cork", "walnut"],
}
## Los altos no se acercan al eje.
const TALL: Array[String] = ["milk", "cereal"]


static func build(definition: TrackDefinition, world: SimWorld,
		zones: Array[Dictionary]) -> void:
	# En el puente no hay lugar fuera de la calzada.
	TrackMovables.build(definition, world, zones, SEED, KINDS, TALL, ["bridge"] as Array[String])


## Radio del contorno visto desde arriba.
static func footprint(def: MovableDef) -> float:
	return TrackMovables.footprint(def)
