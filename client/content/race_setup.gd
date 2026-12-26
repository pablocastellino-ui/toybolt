extends RefCounted
## Arma la configuración de carrera a partir del contenido.

const ARCHETYPES: Array[String] = ["balanced", "light", "agile", "heavy"]


static func archetype(name: String) -> VehicleStats:
	return load("res://content/vehicles/archetypes/%s.tres" % name) as VehicleStats


## Todos de la misma categoría; los arquetipos se reparten en orden.
static func create(participant_count: int, category: VehicleState.Category) -> RaceConfig:
	var config := RaceConfig.new()
	config.ground_tuning = load("res://content/vehicles/tuning/ground.tres") as VehicleTuning
	config.air_tuning = load("res://content/vehicles/tuning/air.tres") as VehicleTuning
	for index: int in participant_count:
		var participant := RaceParticipant.new()
		participant.category = category
		participant.stats = archetype(ARCHETYPES[index % ARCHETYPES.size()])
		config.participants.append(participant)
	return config
