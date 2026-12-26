class_name RaceSimulation
extends RefCounted

var config: RaceConfig
var world: SimWorld
var track: TrackDefinition
var state: RaceState = RaceState.new()

# Única fuente de azar de la carrera: no usar el generador global.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(race_config: RaceConfig, sim_world: SimWorld,
		track_definition: TrackDefinition) -> void:
	assert(race_config.validate().is_empty(), "RaceConfig inválida")
	assert(track_definition.spawns.size() >= race_config.participants.size(), "faltan salidas")
	config = race_config
	world = sim_world
	track = track_definition
	_rng.seed = config.race_seed
	_create_grid()


## Inicia la carrera. No hace nada si ya se había iniciado.
func start() -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase == RaceState.Phase.WAITING:
		state.phase = RaceState.Phase.RUNNING
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_STARTED))
	return events


## Avanza un paso. Quien no tenga entrada avanza con los controles sueltos.
func step(inputs: Dictionary[int, VehicleInput]) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase != RaceState.Phase.RUNNING:
		return events
	state.tick += 1
	for vehicle: VehicleState in state.vehicles:
		var input: VehicleInput = inputs.get(vehicle.id)
		if input == null:
			input = VehicleInput.new()
		input.sanitize()
		var stats: VehicleStats = config.participants[vehicle.id].stats
		var tuning: VehicleTuning = config.tuning_for(vehicle.category)
		if vehicle.category == VehicleState.Category.AIR:
			AirProfile.step(vehicle, input, tuning, stats, world, track, SimClock.TICK_DELTA)
		else:
			GroundProfile.step(vehicle, input, tuning, stats, world, track, SimClock.TICK_DELTA)
	if state.tick >= config.max_ticks:
		state.phase = RaceState.Phase.FINISHED
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_FINISHED))
	return events


func _create_grid() -> void:
	for index: int in config.participants.size():
		var participant: RaceParticipant = config.participants[index]
		var tuning: VehicleTuning = config.tuning_for(participant.category)
		var spawn: Transform3D = track.spawns[index]
		var point: Vector3 = spawn.origin
		if participant.category == VehicleState.Category.AIR:
			point.y += tuning.flight_height
		var vehicle := VehicleState.new()
		vehicle.id = index
		vehicle.category = participant.category
		VehicleMotion.place(vehicle, point, -spawn.basis.z, tuning, participant.stats, world)
		state.vehicles.append(vehicle)
