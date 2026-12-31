extends RefCounted
## Arma la configuración de carrera a partir del contenido.

const ARCHETYPES: Array[String] = ["balanced", "light", "agile", "heavy"]


static func archetype(name: String) -> VehicleStats:
	return load("res://content/vehicles/archetypes/%s.tres" % name) as VehicleStats


## Los recursos se comparten: basta con comparar la referencia.
static func archetype_index(stats: VehicleStats) -> int:
	for index: int in ARCHETYPES.size():
		if archetype(ARCHETYPES[index]) == stats:
			return index
	return 0


const POWERUPS: Array[String] = ["guided_missile", "armor", "rocket_booster", "napalm",
		"smoke_screen", "machine_gun", "cannon", "countermeasures", "jump_jet", "mines", "emp",
		"airstrike"]


## Todos de la misma categoría; los arquetipos se reparten en orden.
static func create(participant_count: int, category: VehicleState.Category,
		bots: bool = false) -> RaceConfig:
	var config := RaceConfig.new()
	config.ground_tuning = load("res://content/vehicles/tuning/ground.tres") as VehicleTuning
	config.air_tuning = load("res://content/vehicles/tuning/air.tres") as VehicleTuning
	config.space_tuning = load("res://content/vehicles/tuning/space.tres") as VehicleTuning
	for name: String in POWERUPS:
		config.powerups.append(load("res://content/powerups/%s.tres" % name) as PowerupDef)
	config.powerup_odds = load("res://content/powerups/odds.tres") as PowerupOdds
	config.bot_difficulty = load("res://content/bots/normal.tres") as BotDifficulty
	for index: int in participant_count:
		var participant := RaceParticipant.new()
		participant.category = category
		participant.is_bot = bots
		participant.stats = archetype(ARCHETYPES[index % ARCHETYPES.size()])
		config.participants.append(participant)
	return config
