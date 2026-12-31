extends Node
## Arranque headless de una carrera. Argumentos tras "--":
## --seed=N --participants=N --ticks=N --laps=N --category=ground|air|space --track=ID
## --bots --autopilot --realtime

const EXIT_OK: int = 0
const EXIT_BAD_ARGUMENT: int = 2

const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceReport: GDScript = preload("res://server/race_report.gd")
const CATEGORIES: Dictionary[String, VehicleState.Category] = {
	"ground": VehicleState.Category.GROUND,
	"air": VehicleState.Category.AIR,
	"space": VehicleState.Category.SPACE,
}

var _simulation: RaceSimulation
var _report: RaceReport = RaceReport.new()
var _seed: int = 0
var _participants: int = RaceConfig.MAX_PARTICIPANTS
var _ticks: int = 14400
var _laps: int = 3
var _category: String = "ground"
var _track_id: String = TrackRegistry.DEFAULT
var _bots: bool = false
var _autopilot: bool = false
var _realtime: bool = false
var _started_msec: int = 0


func _ready() -> void:
	set_physics_process(false)
	var errors: PackedStringArray = _parse_arguments(OS.get_cmdline_user_args())
	var config: RaceConfig = null
	if errors.is_empty():
		config = RaceSetup.create(_participants, CATEGORIES[_category], _bots)
		config.race_seed = _seed
		config.max_ticks = _ticks
		config.laps = _laps
		errors = config.validate()
	if not errors.is_empty():
		for error: String in errors:
			printerr(error)
		get_tree().quit(EXIT_BAD_ARGUMENT)
		return

	var track: TrackBuilder = TrackRegistry.scene(_track_id).instantiate()
	add_child(track)
	var definition: TrackDefinition = track.build()
	_started_msec = Time.get_ticks_msec()
	track.place_terrain(config)
	_simulation = RaceSimulation.new(config, track.create_world(), definition)
	_report.add(_simulation.start())
	if _realtime:
		set_physics_process(true)
		return
	while _simulation.state.phase != RaceState.Phase.FINISHED:
		_step()
	_finish()


func _physics_process(_delta: float) -> void:
	_step()
	if _simulation.state.phase == RaceState.Phase.FINISHED:
		set_physics_process(false)
		_finish()


func _step() -> void:
	var inputs: Dictionary[int, VehicleInput] = {}
	if _autopilot:
		var config: RaceConfig = _simulation.config
		for vehicle: VehicleState in _simulation.state.vehicles:
			inputs[vehicle.id] = PathFollower.drive(vehicle, config.tuning_for(vehicle.category),
					config.participants[vehicle.id].stats, _simulation.track)
	_report.add(_simulation.step(inputs))


func _finish() -> void:
	print(JSON.stringify({
		"seed": _simulation.config.race_seed,
		"participants": _simulation.config.participants.size(),
		"category": _category,
		"track": _track_id,
		"laps": _laps,
		"ticks": _simulation.state.tick,
		"digest": _simulation.state.digest(),
		"elapsed_ms": Time.get_ticks_msec() - _started_msec,
		"classification": _report.classification(_simulation),
		"respawns": _report.respawns,
		"movable_hits": _report.movable_hits,
		"powerups_used": _report.used,
		"powerup_hits": _report.hits,
	}, "", false))
	get_tree().quit(EXIT_OK)


func _parse_arguments(arguments: PackedStringArray) -> PackedStringArray:
	var errors := PackedStringArray()
	for argument: String in arguments:
		if argument == "--realtime":
			_realtime = true
			continue
		if argument == "--autopilot":
			_autopilot = true
			continue
		if argument == "--bots":
			_bots = true
			continue
		var parts: PackedStringArray = argument.split("=", true, 1)
		var key: String = parts[0]
		if key == "--category" or key == "--track":
			var known: bool = parts.size() == 2 and (CATEGORIES.has(parts[1])
					if key == "--category" else TrackRegistry.has(parts[1]))
			if not known:
				errors.append("Valor inválido: %s" % argument)
			elif key == "--category":
				_category = parts[1]
			else:
				_track_id = parts[1]
			continue
		if key not in ["--seed", "--participants", "--ticks", "--laps"]:
			errors.append("Argumento desconocido: %s" % argument)
			continue
		# El límite de longitud evita desbordar el entero de 64 bits.
		if parts.size() != 2 or not parts[1].is_valid_int() or parts[1].length() > 18:
			errors.append("Valor inválido: %s" % argument)
			continue
		var value: int = parts[1].to_int()
		match key:
			"--seed":
				_seed = value
			"--participants":
				_participants = value
			"--ticks":
				_ticks = value
			"--laps":
				_laps = value
	# Un valor fuera de rango llega a validate() con la lista vacía o excedida.
	_participants = clampi(_participants, 0, RaceConfig.MAX_PARTICIPANTS + 1)
	return errors
