extends Node
## Arranque headless de una carrera. Argumentos tras "--":
## --seed=N --participants=N --ticks=N --realtime

const EXIT_OK: int = 0
const EXIT_BAD_ARGUMENT: int = 2

var _simulation: RaceSimulation
var _realtime: bool = false
var _started_msec: int = 0


func _ready() -> void:
	set_physics_process(false)
	var config := RaceConfig.new()
	var errors: PackedStringArray = _parse_arguments(OS.get_cmdline_user_args(), config)
	if errors.is_empty():
		errors = config.validate()
	if not errors.is_empty():
		for error: String in errors:
			printerr(error)
		get_tree().quit(EXIT_BAD_ARGUMENT)
		return

	_started_msec = Time.get_ticks_msec()
	_simulation = RaceSimulation.new(config)
	_simulation.start()
	if _realtime:
		set_physics_process(true)
		return
	while _simulation.state.phase == RaceState.Phase.RUNNING:
		_step()
	_finish()


func _physics_process(_delta: float) -> void:
	_step()
	if _simulation.state.phase == RaceState.Phase.FINISHED:
		set_physics_process(false)
		_finish()


func _step() -> void:
	var inputs: Dictionary[int, VehicleInput] = {}
	_simulation.step(inputs)


func _finish() -> void:
	print(JSON.stringify({
		"seed": _simulation.config.race_seed,
		"participants": _simulation.config.participant_count,
		"ticks": _simulation.state.tick,
		"digest": _simulation.state.digest(),
		"elapsed_ms": Time.get_ticks_msec() - _started_msec,
	}, "", false))
	get_tree().quit(EXIT_OK)


func _parse_arguments(arguments: PackedStringArray, config: RaceConfig) -> PackedStringArray:
	var errors := PackedStringArray()
	for argument: String in arguments:
		if argument == "--realtime":
			_realtime = true
			continue
		var parts: PackedStringArray = argument.split("=", true, 1)
		var key: String = parts[0]
		if key not in ["--seed", "--participants", "--ticks"]:
			errors.append("Argumento desconocido: %s" % argument)
			continue
		# El límite de longitud evita desbordar el entero de 64 bits.
		if parts.size() != 2 or not parts[1].is_valid_int() or parts[1].length() > 18:
			errors.append("Valor inválido: %s" % argument)
			continue
		var value: int = parts[1].to_int()
		match key:
			"--seed":
				config.race_seed = value
			"--participants":
				config.participant_count = value
			"--ticks":
				config.max_ticks = value
	return errors
