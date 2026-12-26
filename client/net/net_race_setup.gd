class_name NetRaceSetup
extends RefCounted
## Configuración de la carrera en el cliente, a partir del aviso de inicio.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")


static func create(info: Dictionary) -> RaceConfig:
	var participants: Array = info["participants"]
	var config: RaceConfig = RaceSetup.create(participants.size(), info["category"])
	for index: int in participants.size():
		config.participants[index].stats = RaceSetup.archetype(
				RaceSetup.ARCHETYPES[participants[index]["archetype"]])
	config.laps = info["laps"]
	config.countdown_ticks = info["countdown_ticks"]
	config.max_ticks = info["max_ticks"]
	config.finish_countdown_ticks = info["finish_countdown_ticks"]
	return config
