extends RefCounted
## Modelo y nombre de cada vehículo: uno por categoría y arquetipo. El orden es el de
## RaceSetup.ARCHETYPES.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")

const CARS: Array[GDScript] = [
	preload("res://presentation/hatch_model.gd"),
	preload("res://presentation/buggy_model.gd"),
	preload("res://presentation/roadster_model.gd"),
	preload("res://presentation/pickup_model.gd"),
]
const AIRCRAFT: Array[GDScript] = [
	preload("res://presentation/plane_model.gd"),
	preload("res://presentation/fighter_model.gd"),
	preload("res://presentation/biplane_model.gd"),
	preload("res://presentation/seaplane_model.gd"),
]
const SHIPS: Array[GDScript] = [
	preload("res://presentation/interceptor_model.gd"),
	preload("res://presentation/shuttle_model.gd"),
	preload("res://presentation/saucer_model.gd"),
	preload("res://presentation/freighter_model.gd"),
]
const CAR_NAMES: Array[String] = ["Compacto", "Buggy", "Deportivo", "Camioneta"]
const AIRCRAFT_NAMES: Array[String] = ["Avioneta", "Caza", "Biplano", "Hidroavión"]
const SHIP_NAMES: Array[String] = ["Interceptor", "Transbordador", "Platillo", "Carguero"]
const ARCHETYPE_NAMES: Array[String] = ["Equilibrado", "Ligero", "Ágil", "Pesado"]


static func create(category: VehicleState.Category, archetype: int,
		paint: ToyPalette.Paint) -> ToyModel:
	var models: Array[GDScript] = CARS
	match category:
		VehicleState.Category.AIR:
			models = AIRCRAFT
		VehicleState.Category.SPACE:
			models = SHIPS
	return models[archetype].new(paint)


static func vehicle_name(category: VehicleState.Category, archetype: int) -> String:
	match category:
		VehicleState.Category.AIR:
			return AIRCRAFT_NAMES[archetype]
		VehicleState.Category.SPACE:
			return SHIP_NAMES[archetype]
	return CAR_NAMES[archetype]


## Opciones de los menús: nombre y arquetipo.
static func labels(category: VehicleState.Category) -> Array[String]:
	var result: Array[String] = []
	for index: int in ARCHETYPE_NAMES.size():
		result.append("%s (%s)" % [vehicle_name(category, index),
				ARCHETYPE_NAMES[index].to_lower()])
	return result


## Cuando la categoría todavía no se conoce.
static func labels_for_any() -> Array[String]:
	var result: Array[String] = []
	for index: int in ARCHETYPE_NAMES.size():
		result.append("%s (%s, %s o %s)" % [ARCHETYPE_NAMES[index], CAR_NAMES[index].to_lower(),
				AIRCRAFT_NAMES[index].to_lower(), SHIP_NAMES[index].to_lower()])
	return result
