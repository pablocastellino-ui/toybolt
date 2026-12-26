class_name RaceSimulation
extends RefCounted

const GRID_COLUMNS: int = 2
const GRID_SPACING_X: float = 4.0
const GRID_SPACING_Z: float = 5.0

var config: RaceConfig
var state: RaceState = RaceState.new()

# Única fuente de azar de la carrera: no usar el generador global.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(race_config: RaceConfig) -> void:
	assert(race_config.validate().is_empty(), "RaceConfig inválida")
	config = race_config
	_rng.seed = config.race_seed
	_create_grid()


## Inicia la carrera. No hace nada si ya se había iniciado.
func start() -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase == RaceState.Phase.WAITING:
		state.phase = RaceState.Phase.RUNNING
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_STARTED))
	return events


## Avanza un paso. Todavía ningún sistema consume las entradas.
func step(_inputs: Dictionary[int, VehicleInput]) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase != RaceState.Phase.RUNNING:
		return events
	state.tick += 1
	if state.tick >= config.max_ticks:
		state.phase = RaceState.Phase.FINISHED
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_FINISHED))
	return events


# Grilla de salida: filas hacia +Z (atrás), centradas en X.
func _create_grid() -> void:
	for index: int in config.participant_count:
		var column: int = index % GRID_COLUMNS
		var row: int = floori(float(index) / GRID_COLUMNS)
		var vehicle := VehicleState.new()
		vehicle.id = index
		vehicle.position = Vector3(
				(column - (GRID_COLUMNS - 1) * 0.5) * GRID_SPACING_X, 0.0, row * GRID_SPACING_Z)
		state.vehicles.append(vehicle)
