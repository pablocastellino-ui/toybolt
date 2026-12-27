extends SceneTree
## Corre carreras completas de bots con semillas consecutivas y escribe una línea JSON
## por carrera. Argumentos tras "--":
## --out=ARCHIVO --races=N --seed-start=N --seed-step=N --track=ID --category=ground|air|space

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceReport: GDScript = preload("res://server/race_report.gd")

## Tope de seguridad: 10 minutos de carrera sin cuenta final.
const MAX_TICKS: int = 36000
## En el orden de VehicleState.Category.
const CATEGORIES: Array[String] = ["ground", "air", "space"]


func _initialize() -> void:
	# Las consultas físicas necesitan que el árbol ya haya iniciado.
	await process_frame
	var options: Dictionary[String, String] = {
		"out": "", "races": "1", "seed-start": "1", "seed-step": "1",
		"track": TrackRegistry.DEFAULT, "category": "ground",
	}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not options.has(parts[0]):
			printerr("Argumento desconocido: %s" % argument)
			quit(2)
			return
		options[parts[0]] = parts[1]
	if not TrackRegistry.SCENES.has(options["track"]) \
			or options["category"] not in CATEGORIES:
		printerr("Pista o categoría desconocida")
		quit(2)
		return
	var file: FileAccess = FileAccess.open(options["out"], FileAccess.WRITE)
	if file == null:
		printerr("No se puede escribir: %s" % options["out"])
		quit(2)
		return

	var track: TrackBuilder = TrackRegistry.scene(options["track"]).instantiate()
	root.add_child(track)
	var definition: TrackDefinition = track.build()
	var world: SimWorld = track.create_world()
	var category: VehicleState.Category = CATEGORIES.find(options["category"]) as VehicleState.Category
	for race: int in options["races"].to_int():
		var race_seed: int = options["seed-start"].to_int() \
				+ race * options["seed-step"].to_int()
		file.store_line(JSON.stringify(_race(race_seed, category, world, definition)))
		file.flush()
	quit(0)


func _race(race_seed: int, category: VehicleState.Category, world: SimWorld,
		definition: TrackDefinition) -> Dictionary:
	var config: RaceConfig = RaceSetup.create(RaceConfig.MAX_PARTICIPANTS, category, true)
	config.race_seed = race_seed
	config.max_ticks = MAX_TICKS
	config.finish_countdown_ticks = 0
	# Rota los arquetipos entre puestos de salida para no favorecer a ninguno.
	for index: int in config.participants.size():
		config.participants[index].stats = RaceSetup.archetype(RaceSetup.ARCHETYPES[
				(index + race_seed) % RaceSetup.ARCHETYPES.size()])
	var simulation := RaceSimulation.new(config, world, definition)
	var report: RaceReport = RaceReport.new()
	report.add(simulation.start())
	var started: int = Time.get_ticks_usec()
	while simulation.state.phase != RaceState.Phase.FINISHED:
		report.add(simulation.step({}))
	return {
		"seed": race_seed,
		"ticks": simulation.state.tick,
		"usec_per_tick": float(Time.get_ticks_usec() - started) / simulation.state.tick,
		"classification": report.classification(simulation),
		"respawns": report.respawns,
		"used": report.used,
		"hits": report.hits,
		"absorbed": report.absorbed,
	}
