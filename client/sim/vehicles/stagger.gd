class_name Stagger
extends RefCounted
## Desestabilización por un impacto (RF-92): el vehículo da un coletazo hacia un
## lado, vuelve a su rumbo y mientras tanto responde menos al volante.

const TICKS: int = 42
## Desvío máximo del rumbo, a mitad del efecto.
const GROUND_SWING_DEGREES: float = 20.0
const AIR_SWING_DEGREES: float = 14.0
const AIR_ROLL_DEGREES: float = 45.0
## Parte del volante que conserva el piloto.
const STEER_FACTOR: float = 0.6
## Agarre lateral máximo del auto mientras dura.
const GRIP: float = 2.0


## push es la dirección del impacto: la cola se va hacia ese lado.
## percent es la fuerza respecto de la de un misil.
static func begin(state: VehicleState, push: Vector3, percent: int = 100) -> void:
	var left: bool = push.dot(Basis(state.rotation).x) >= 0.0
	state.stagger_ticks = TICKS if left else -TICKS
	state.stagger_percent = percent


static func clear(state: VehicleState) -> void:
	state.stagger_ticks = 0
	state.stagger_percent = 100


static func advance(state: VehicleState) -> void:
	state.stagger_ticks -= signi(state.stagger_ticks)
	if state.stagger_ticks == 0:
		state.stagger_percent = 100


## Velocidad de giro añadida (rad/s). Su suma en todo el efecto es nula.
static func yaw_rate(state: VehicleState, swing_degrees: float) -> float:
	return _wave(state) * deg_to_rad(swing_degrees) * PI / (TICKS * SimClock.TICK_DELTA)


static func roll(state: VehicleState) -> float:
	return _wave(state) * deg_to_rad(AIR_ROLL_DEGREES)


static func steer_factor(state: VehicleState) -> float:
	if state.stagger_ticks == 0:
		return 1.0
	return lerpf(1.0, STEER_FACTOR, state.stagger_percent / 100.0)


## Agarre del auto: nunca más que el propio.
static func grip(state: VehicleState, own: float) -> float:
	if state.stagger_ticks == 0:
		return own
	return minf(own, lerpf(own, GRIP, state.stagger_percent / 100.0))


static func _wave(state: VehicleState) -> float:
	if state.stagger_ticks == 0:
		return 0.0
	var progress: float = 1.0 - (absi(state.stagger_ticks) + 0.5) / TICKS
	return signf(state.stagger_ticks) * sin(TAU * progress) * state.stagger_percent / 100.0
