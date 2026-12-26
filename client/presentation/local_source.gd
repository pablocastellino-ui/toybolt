extends "res://presentation/race_source.gd"
## Carrera contra bots simulada en este equipo.

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const PlayerInput: GDScript = preload("res://presentation/player_input.gd")

var simulation: RaceSimulation

var _options: RaceOptions
var _input: PlayerInput = PlayerInput.new()
var _previous: Array[VehicleState] = []


func _init(options: RaceOptions, sim_world: SimWorld, definition: TrackDefinition) -> void:
	_options = options
	world = sim_world
	track = definition
	simulation = RaceSimulation.new(options.create_config(), world, track)
	config = simulation.config
	state = simulation.state
	player_id = options.player_id()
	category = options.category
	_input.autopilot = options.autopilot


func paint_of(id: int) -> int:
	return _options.paint_of(id)


func start() -> Array[RaceEvent]:
	return simulation.start()


func physics_step() -> Array[RaceEvent]:
	_previous.clear()
	for vehicle: VehicleState in state.vehicles:
		_previous.append(vehicle.duplicate_state())
	var input: VehicleInput = _input.read(self, SimClock.TICK_DELTA, state.tick)
	var inputs: Dictionary[int, VehicleInput] = {player_id: input}
	return simulation.step(inputs)


func previous(id: int) -> VehicleState:
	return state.vehicles[id] if _previous.is_empty() else _previous[id]


func weight() -> float:
	return Engine.get_physics_interpolation_fraction()
