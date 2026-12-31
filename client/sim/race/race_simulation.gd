class_name RaceSimulation
extends RefCounted
## Avanza la carrera. Orden por paso: entradas, bots, vehículos, choques, powerups,
## daño, progreso y eventos. Los obstáculos sueltos van tras los choques.

## Separación buscada entre vehículos al empezar una batalla, y frente libre de quien vuela.
const SPAWN_GAP: float = 40.0
const SPAWN_AHEAD: float = 25.0

var config: RaceConfig
var world: SimWorld
var track: TrackDefinition
var state: RaceState = RaceState.new()
## Entradas aplicadas en el último paso, por id. Derivadas: no forman parte del estado.
var last_inputs: Array[VehicleInput] = []

# Única fuente de azar de la carrera: no usar el generador global.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
# Generador auxiliar de los bots; su estado vive en la memoria de cada uno.
var _bot_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(race_config: RaceConfig, sim_world: SimWorld,
		track_definition: TrackDefinition) -> void:
	assert(race_config.validate().is_empty(), "RaceConfig inválida")
	assert(track_definition.spawns.size() >= race_config.participants.size(), "faltan salidas")
	assert(race_config.is_battle() == track_definition.is_arena(),
			"la batalla se corre en una arena, y la carrera en una pista")
	config = race_config
	world = sim_world
	track = track_definition
	track.prepare()
	_rng.seed = config.race_seed
	state.capsule_ticks.resize(track.capsules.size())
	state.movables = Movables.create(track.movables)
	if config.is_battle():
		_create_battle()
		PowerupSystem.setup_battle_capsules(state, track, _rng)
	else:
		_create_grid()
	state.rng_state = _rng.state


## Inicia la cuenta regresiva. No hace nada si ya se había iniciado.
func start() -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase == RaceState.Phase.WAITING:
		state.phase = RaceState.Phase.COUNTDOWN
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_STARTED))
		if config.countdown_ticks == 0:
			_end_countdown(events)
	return events


## Avanza un paso. Quien no tenga entrada avanza con los controles sueltos.
## La entrada de un bot la genera la simulación.
func step(inputs: Dictionary[int, VehicleInput]) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	if state.phase == RaceState.Phase.WAITING or state.phase == RaceState.Phase.FINISHED:
		return events
	state.tick += 1
	if state.phase == RaceState.Phase.COUNTDOWN:
		if state.tick >= config.countdown_ticks:
			_end_countdown(events)
	else:
		_run(inputs, events)
	if state.phase != RaceState.Phase.FINISHED and _is_over():
		state.phase = RaceState.Phase.FINISHED
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.RACE_FINISHED))
	return events


## Un bot es quien tiene memoria de bot en el estado: la configuración no se modifica.
func is_bot(id: int) -> bool:
	return state.bots.has(id)


## Cambia quién conduce un vehículo durante la carrera, sin tocar su estado.
func set_bot(id: int, bot: bool) -> void:
	if bot == is_bot(id):
		return
	if not bot:
		state.bots.erase(id)
		return
	assert(config.bot_difficulty != null, "falta la dificultad de los bots")
	var memory: BotMemory = BotDriver.create_memory(config.race_seed, id, _bot_rng)
	memory.best_checkpoint = state.vehicles[id].checkpoints_passed
	state.bots[id] = memory


func _run(inputs: Dictionary[int, VehicleInput], events: Array[RaceEvent]) -> void:
	_rng.state = state.rng_state
	var applied: Array[VehicleInput] = []
	for vehicle: VehicleState in state.vehicles:
		applied.append(_input_for(vehicle, inputs))
	last_inputs = applied
	for vehicle: VehicleState in state.vehicles:
		_move(vehicle, applied[vehicle.id], events)
	if config.is_battle():
		Battle.drop_fallen(state, track, events)
	VehicleCollisions.resolve(state, config, world, events, track)
	_step_movables(events)
	var first_use: int = events.size()
	for vehicle: VehicleState in state.vehicles:
		PowerupSystem.use(state, config, track, world, vehicle, applied[vehicle.id], events)
		PowerupSystem.emit(state, config, world, vehicle)
	# Lo que afecta a otros sin proyectil lo decide solo la carrera, no la predicción.
	Emp.apply_uses(state, config, events, first_use)
	Airstrike.step(state, config, world, _rng, events)
	PowerupSystem.collect_capsules(state, config, track, _rng, events)
	Missiles.step(state, config, track, world, events)
	Hazards.step(state, config, events, track, world)
	if config.is_battle():
		Battle.rank(state)
	else:
		for vehicle: VehicleState in state.vehicles:
			RaceProgress.update(state, config, track, vehicle, events)
		RaceProgress.rank(state, track)
	if state.finish_deadline < 0 and config.finish_countdown_ticks > 0 and _finished_count() > 0:
		state.finish_deadline = state.tick + config.finish_countdown_ticks
	state.rng_state = _rng.state


func _step_movables(events: Array[RaceEvent]) -> void:
	if state.movables.is_empty():
		return
	var positions := PackedVector3Array()
	var grid: SpotGrid = track.movable_grid()
	var away: PackedInt32Array = Movables.displaced(state.movables)
	for vehicle: VehicleState in state.vehicles:
		if vehicle.is_active():
			var near: Array[MovableState] = Movables.near(state.movables, grid, away,
					vehicle.position)
			if not near.is_empty():
				var event: RaceEvent = VehicleMovables.event(state, vehicle,
						VehicleMovables.collide(vehicle, near, track.movables, config, world))
				if event != null:
					events.append(event)
		positions.append(vehicle.position)
	Movables.step(state.movables, track.movables, world, SimClock.TICK_DELTA, positions, grid)


# Se calcula antes de mover a nadie: todos deciden sobre el mismo estado.
func _input_for(vehicle: VehicleState,
		inputs: Dictionary[int, VehicleInput]) -> VehicleInput:
	var participant: RaceParticipant = config.participants[vehicle.id]
	var input: VehicleInput = null
	if vehicle.is_eliminated():
		return VehicleInput.new()
	if vehicle.is_finished():
		# Por la línea central, que las pistas dejan libre de obstáculos.
		input = PathFollower.drive(vehicle, config.tuning_for(vehicle.category),
				participant.stats, track)
	elif is_bot(vehicle.id):
		input = BotDriver.drive(vehicle, state.bots[vehicle.id], state, config, track, world,
				_bot_rng)
	else:
		input = inputs.get(vehicle.id)
	if input == null:
		input = VehicleInput.new()
	input.sanitize()
	return input


func _move(vehicle: VehicleState, input: VehicleInput, events: Array[RaceEvent]) -> void:
	var was_waiting: bool = vehicle.respawn_ticks > 0
	var was_hopping: bool = vehicle.bounce_ticks > 0
	VehicleStep.step(vehicle, input, config, world, track)
	if not was_hopping and vehicle.bounce_ticks > 0:
		events.append(RaceEvent.new(state.tick, RaceEvent.Type.LANDED, vehicle.id,
				vehicle.position, roundi(vehicle.landing_speed)))
	if was_waiting != (vehicle.respawn_ticks > 0):
		if not was_waiting and vehicle.integrity <= 0:
			events.append(RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, vehicle.id,
					vehicle.position))
		events.append(RaceEvent.new(state.tick,
				RaceEvent.Type.RESPAWNED if was_waiting else RaceEvent.Type.RESPAWN_STARTED,
				vehicle.id, vehicle.position, vehicle.respawn_cause))


func _end_countdown(events: Array[RaceEvent]) -> void:
	state.phase = RaceState.Phase.RUNNING
	events.append(RaceEvent.new(state.tick, RaceEvent.Type.COUNTDOWN_ENDED))


func _finished_count() -> int:
	var count: int = 0
	for vehicle: VehicleState in state.vehicles:
		count += int(vehicle.is_finished())
	return count


func _is_over() -> bool:
	if config.is_battle():
		return state.tick >= config.max_ticks or Battle.alive(state) <= 1
	return state.tick >= config.max_ticks \
			or _finished_count() == state.vehicles.size() \
			or (state.finish_deadline >= 0 and state.tick >= state.finish_deadline)


func _create_grid() -> void:
	for index: int in config.participants.size():
		var participant: RaceParticipant = config.participants[index]
		var tuning: VehicleTuning = config.tuning_for(participant.category)
		var spawn: Transform3D = track.spawns[index]
		var point: Vector3 = spawn.origin
		var vehicle := VehicleState.new()
		vehicle.id = index
		if participant.category != VehicleState.Category.GROUND:
			# Repartidos en los niveles para que la salida no se amontone.
			vehicle.flight_level = index % tuning.flight_levels.size()
			point.y += tuning.level_height(vehicle.flight_level)
		vehicle.category = participant.category
		VehicleMotion.place(vehicle, point, -spawn.basis.z, tuning, participant.stats, world)
		vehicle.track_offset = track.closest_offset(spawn.origin)
		state.vehicles.append(vehicle)
		if participant.is_bot:
			state.bots[index] = BotDriver.create_memory(config.race_seed, index, _bot_rng)
	RaceProgress.rank(state, track)


# Cada vehículo toma al azar un lugar de aparición, lejos de los ya ubicados (RF-106).
func _create_battle() -> void:
	var order: PackedInt32Array = PackedInt32Array(range(track.spawns.size()))
	for index: int in range(order.size() - 1, 0, -1):
		var other: int = _rng.randi_range(0, index)
		var swap: int = order[index]
		order[index] = order[other]
		order[other] = swap
	var taken := PackedVector3Array()
	for index: int in config.participants.size():
		var participant: RaceParticipant = config.participants[index]
		var tuning: VehicleTuning = config.tuning_for(participant.category)
		var vehicle := VehicleState.new()
		vehicle.id = index
		vehicle.category = participant.category
		if participant.category != VehicleState.Category.GROUND:
			vehicle.flight_level = index % tuning.flight_levels.size()
		var at: int = _pick_spawn(order, taken, vehicle, tuning)
		var spawn: Transform3D = track.spawns[order[at]]
		order.remove_at(at)
		taken.append(spawn.origin)
		VehicleMotion.place(vehicle, _spawn_point(spawn, vehicle, tuning), -spawn.basis.z,
				tuning, participant.stats, world)
		state.vehicles.append(vehicle)
		if participant.is_bot:
			state.bots[index] = BotDriver.create_memory(config.race_seed, index, _bot_rng)
	Battle.rank(state)


# Aviones y naves aparecen a la altura de su nivel, que se cuenta desde el piso de la arena.
func _spawn_point(spawn: Transform3D, vehicle: VehicleState, tuning: VehicleTuning) -> Vector3:
	var point: Vector3 = spawn.origin
	if vehicle.category != VehicleState.Category.GROUND:
		point.y = tuning.level_height(vehicle.flight_level)
	return point


# Posición en order del primer lugar a más de SPAWN_GAP de los ocupados; si no hay, el más
# apartado. Quien vuela descarta los que a su altura tienen un mueble encima o delante.
func _pick_spawn(order: PackedInt32Array, taken: PackedVector3Array, vehicle: VehicleState,
		tuning: VehicleTuning) -> int:
	var best: int = 0
	var best_gap: float = -1.0
	for at: int in order.size():
		var spawn: Transform3D = track.spawns[order[at]]
		var gap: float = INF
		for other: Vector3 in taken:
			gap = minf(gap, Vector2(spawn.origin.x - other.x, spawn.origin.z - other.z).length())
		if gap <= best_gap:
			continue
		if vehicle.category != VehicleState.Category.GROUND:
			var point: Vector3 = _spawn_point(spawn, vehicle, tuning)
			if world.overlap_sphere(point, tuning.collision_radius * 2.0).hit \
					or world.sweep_sphere(point, -spawn.basis.z * SPAWN_AHEAD,
							tuning.collision_radius).hit:
				continue
		best = at
		best_gap = gap
		if gap > SPAWN_GAP:
			break
	return best

