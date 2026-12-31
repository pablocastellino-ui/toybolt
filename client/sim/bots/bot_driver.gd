class_name BotDriver
extends RefCounted
## Bot: conducción a 60 Hz sobre PathFollower y decisiones repartidas a 10 Hz.
## Solo usa lo que un jugador ve: posiciones, cápsulas, manchas y misiles que lo apuntan.

## Pasos casi parado antes de dar marcha atrás.
const BLOCKED_TICKS: int = 40
const BLOCKED_SPEED: float = 9.0
const REVERSE_TICKS: int = 45
## Pasos sin cruzar un punto de control antes de pedir la reaparición.
const IDLE_LIMIT: int = 1500


static func create_memory(race_seed: int, id: int,
		random: RandomNumberGenerator) -> BotMemory:
	var memory := BotMemory.new()
	random.seed = hash([race_seed, id])
	memory.lane = random.randf_range(-4.0, 4.0)
	memory.lateral = memory.lane
	memory.rng_state = random.state
	return memory


static func drive(vehicle: VehicleState, memory: BotMemory, state: RaceState,
		config: RaceConfig, track: TrackDefinition, world: SimWorld,
		random: RandomNumberGenerator) -> VehicleInput:
	if track.is_arena():
		return BotArena.drive(vehicle, memory, state, config, track, world, random)
	var difficulty: BotDifficulty = config.bot_difficulty
	var tuning: VehicleTuning = config.tuning_for(vehicle.category)
	if state.tick % difficulty.error_interval_ticks == vehicle.id * 7:
		random.state = memory.rng_state
		memory.line_error = random.randf_range(-difficulty.line_error, difficulty.line_error)
		memory.rng_state = random.state
	if (state.tick + vehicle.id) % difficulty.decision_interval_ticks == 0:
		BotSteering.choose_line(vehicle, memory, state, config, track, world)
		BotPowerups.decide(vehicle, memory, state, config, track)
	var input: VehicleInput = PathFollower.drive(vehicle, tuning,
			config.participants[vehicle.id].stats, track, memory.lateral, memory.height)
	# A 10 Hz, como el resto de las decisiones; soltar al paso siguiente rearma la tecla.
	if vehicle.category == VehicleState.Category.SPACE \
			and (state.tick + vehicle.id) % difficulty.decision_interval_ticks == 0:
		var side: int = BotSteering.dash_side(vehicle, state, config, track, world)
		if side != 0:
			input.drift = true
			input.steer = side
	input.use_powerup = memory.press
	input.aim_back = memory.press and memory.aim_back
	memory.press = false
	_recover(vehicle, memory, input)
	_give_up(vehicle, memory, input)
	return input


# Trabado contra algo: retrocede girando al revés para despegarse.
static func _recover(vehicle: VehicleState, memory: BotMemory, input: VehicleInput) -> void:
	if vehicle.category == VehicleState.Category.AIR or vehicle.respawn_ticks > 0:
		memory.slow_ticks = 0
		memory.reverse_ticks = 0
		return
	if memory.reverse_ticks > 0:
		memory.reverse_ticks -= 1
		input.throttle = 0.0
		input.brake = 1.0
		# Marcha atrás el volante actúa al revés: se contragira hacia el objetivo.
		input.steer = -input.steer
		return
	var speed: float = Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length()
	memory.slow_ticks = memory.slow_ticks + 1 if speed < BLOCKED_SPEED else 0
	if memory.slow_ticks >= BLOCKED_TICKS:
		memory.slow_ticks = 0
		memory.reverse_ticks = REVERSE_TICKS


# Lo que haría un jugador: reaparecer si omitió un control o no logra avanzar.
static func _give_up(vehicle: VehicleState, memory: BotMemory, input: VehicleInput) -> void:
	if vehicle.checkpoints_passed > memory.best_checkpoint or vehicle.respawn_ticks > 0:
		memory.best_checkpoint = vehicle.checkpoints_passed
		memory.idle_ticks = 0
		return
	memory.idle_ticks += 1
	if vehicle.checkpoint_missed or memory.idle_ticks > IDLE_LIMIT:
		memory.idle_ticks = 0
		input.respawn = true
