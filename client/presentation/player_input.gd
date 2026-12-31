extends RefCounted
## Entrada del jugador en un paso: teclado y mando, o piloto automático.

## Cuánto hay que mantener la tecla para pedir la reaparición.
const RESPAWN_HOLD_SECONDS: float = 0.4

var autopilot: bool = false

var _respawn_held: float = 0.0
## Decisiones del piloto automático entre pasos, en las arenas.
var _memory: BotMemory = BotMemory.new()


## source es la carrera (race_source.gd); tick, el paso al que corresponde.
func read(source: RefCounted, delta: float, tick: int) -> VehicleInput:
	var state: RaceState = source.state
	if autopilot:
		var config: RaceConfig = source.config
		var vehicle: VehicleState = state.vehicles[source.player_id]
		# Sin curva que seguir, conduce como un bot y usa lo que lleva cuando conviene.
		if source.track.is_arena():
			return BotArena.autopilot(vehicle, state, config, source.track, source.world, _memory)
		var automatic: VehicleInput = PathFollower.drive(vehicle,
				config.tuning_for(vehicle.category),
				config.participants[vehicle.id].stats, source.track)
		# Usa lo que lleva cada tanto, para ver los efectos.
		automatic.use_powerup = tick % 240 < 2
		# Como un jugador: en línea no hay quien lo rescate si omite un control.
		automatic.respawn = source.online and vehicle.checkpoint_missed
		return automatic
	var input := VehicleInput.new()
	input.throttle = Input.get_action_strength("accelerate")
	input.brake = Input.get_action_strength("brake")
	input.steer = Input.get_axis("steer_left", "steer_right")
	input.pitch = Input.get_axis("pitch_down", "pitch_up")
	input.drift = Input.is_action_pressed("drift")
	input.use_powerup = Input.is_action_pressed("use_powerup")
	input.aim_back = Input.is_action_pressed("aim_back")
	var held_before: float = _respawn_held
	_respawn_held = _respawn_held + delta if Input.is_action_pressed("respawn") else 0.0
	# Una sola petición por pulsación, aunque se siga manteniendo.
	input.respawn = held_before < RESPAWN_HOLD_SECONDS \
			and _respawn_held >= RESPAWN_HOLD_SECONDS
	return input
