extends SceneTree
## Corre carreras completas de bots con semillas consecutivas y escribe una línea JSON
## por carrera. Argumentos tras "--":
## --out=ARCHIVO --races=N --seed-start=N --seed-step=N --track=ID --category=ground|air|space
## --mode=race|battle --participants=N --terrain=0|1. En batalla, track es el ambiente o su arena.

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceReport: GDScript = preload("res://server/race_report.gd")

## Tope de seguridad: 10 minutos de carrera sin cuenta final.
const MAX_TICKS: int = 36000
## Quien no se aleja STUCK_DISTANCE en este tiempo cuenta como trabado.
const STUCK_TICKS: int = 600
const STUCK_DISTANCE: float = 10.0
## En el orden de VehicleState.Category.
const CATEGORIES: Array[String] = ["ground", "air", "space"]

var _builder: TrackBuilder
var _terrain: bool = true


func _initialize() -> void:
	# Las consultas físicas necesitan que el árbol ya haya iniciado.
	await process_frame
	var options: Dictionary[String, String] = {
		"out": "", "races": "1", "seed-start": "1", "seed-step": "1",
		"track": TrackRegistry.DEFAULT, "category": "ground", "mode": "race",
		"participants": "%d" % RaceConfig.MAX_PARTICIPANTS, "terrain": "1",
	}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not options.has(parts[0]):
			printerr("Argumento desconocido: %s" % argument)
			quit(2)
			return
		options[parts[0]] = parts[1]
	var battle: bool = options["mode"] == "battle"
	var participants: int = options["participants"].to_int()
	if battle and not TrackRegistry.is_arena(options["track"]):
		options["track"] = TrackRegistry.arena_of(options["track"])
	var known: bool = TrackRegistry.is_arena(options["track"]) if battle \
			else TrackRegistry.has(options["track"])
	if not known or options["mode"] not in ["race", "battle"] \
			or participants < (2 if battle else 1) or participants > RaceConfig.MAX_PARTICIPANTS \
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
	_builder = track
	_terrain = options["terrain"] != "0"
	var category: VehicleState.Category = CATEGORIES.find(options["category"]) as VehicleState.Category
	for race: int in options["races"].to_int():
		var race_seed: int = options["seed-start"].to_int() \
				+ race * options["seed-step"].to_int()
		var result: Dictionary = _battle(race_seed, category, participants, world, definition) \
				if battle else _race(race_seed, category, participants, world, definition)
		file.store_line(JSON.stringify(result))
		file.flush()
	quit(0)


func _race(race_seed: int, category: VehicleState.Category, participants: int,
		world: SimWorld, definition: TrackDefinition) -> Dictionary:
	var config: RaceConfig = RaceSetup.create(participants, category, true)
	config.race_seed = race_seed
	config.max_ticks = MAX_TICKS
	config.finish_countdown_ticks = 0
	# Rota los arquetipos entre puestos de salida para no favorecer a ninguno.
	for index: int in config.participants.size():
		config.participants[index].stats = RaceSetup.archetype(RaceSetup.ARCHETYPES[
				(index + race_seed) % RaceSetup.ARCHETYPES.size()])
	config.terrain = _terrain
	_builder.place_terrain(config)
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
		"terrain": definition.terrain.size(),
		"used": report.used,
		"hits": report.hits,
		"absorbed": report.absorbed,
	}


func _battle(race_seed: int, category: VehicleState.Category, participants: int,
		world: SimWorld, definition: TrackDefinition) -> Dictionary:
	var config: RaceConfig = RaceSetup.create(participants, category, true)
	config.race_seed = race_seed
	config.use_battle()
	for index: int in config.participants.size():
		config.participants[index].stats = RaceSetup.archetype(RaceSetup.ARCHETYPES[
				(index + race_seed) % RaceSetup.ARCHETYPES.size()])
	config.terrain = _terrain
	_builder.place_terrain(config)
	var simulation := RaceSimulation.new(config, world, definition)
	simulation.start()
	var used: Dictionary = {}
	var wrecks: Dictionary = {}
	var anchors: Array[Vector3] = []
	var since := PackedInt32Array()
	anchors.resize(participants)
	since.resize(participants)
	var stuck := PackedStringArray()
	var usec: int = 0
	while simulation.state.phase != RaceState.Phase.FINISHED:
		var started: int = Time.get_ticks_usec()
		var events: Array[RaceEvent] = simulation.step({})
		usec += Time.get_ticks_usec() - started
		for event: RaceEvent in events:
			if event.type == RaceEvent.Type.POWERUP_USED:
				used[event.powerup] = used.get(event.powerup, 0) + 1
			elif event.type == RaceEvent.Type.WRECKED:
				var cause: String = String(event.powerup) if event.powerup != &"" \
						else ("choque" if event.other_id >= 0 else "caida")
				wrecks[cause] = wrecks.get(cause, 0) + 1
		var tick: int = simulation.state.tick
		for vehicle: VehicleState in simulation.state.vehicles:
			if vehicle.is_eliminated() or simulation.state.phase == RaceState.Phase.COUNTDOWN \
					or vehicle.position.distance_to(anchors[vehicle.id]) > STUCK_DISTANCE:
				_note_stuck(stuck, vehicle.id, anchors[vehicle.id], tick - since[vehicle.id], "")
				anchors[vehicle.id] = vehicle.position
				since[vehicle.id] = tick
	for vehicle: VehicleState in simulation.state.vehicles:
		if not vehicle.is_eliminated():
			_note_stuck(stuck, vehicle.id, anchors[vehicle.id],
					simulation.state.tick - since[vehicle.id], ", seguía al terminar")
	return {
		"seed": race_seed,
		"ticks": simulation.state.tick - config.countdown_ticks,
		"usec_per_tick": float(usec) / simulation.state.tick,
		"alive": Battle.alive(simulation.state),
		"terrain": definition.terrain.size(),
		"used": used,
		"wrecks": wrecks,
		"stuck": stuck,
	}


func _note_stuck(stuck: PackedStringArray, id: int, at: Vector3, ticks: int,
		suffix: String) -> void:
	if ticks >= STUCK_TICKS:
		stuck.append("id %d en %s durante %d s%s" % [id, at.round(),
				ticks / SimClock.seconds_to_ticks(1.0), suffix])
