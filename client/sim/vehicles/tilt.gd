class_name Tilt
extends RefCounted
## Marcha en dos ruedas (RF-96): un auto que no alcanza a tomar una rampa y la roza con el
## costado sigue sobre las ruedas del lado opuesto, tambaleando, y después vuelve a apoyar.
## La inclinación no entra en la orientación simulada: la dibuja la vista con angle().

const TICKS: int = 120
const RISE_TICKS: float = 14.0
const FALL_TICKS: float = 16.0
const ANGLE_DEGREES: float = 30.0
const WOBBLE_DEGREES: float = 6.0
const WOBBLES: float = 5.0
## Vaivén del rumbo, de suma nula.
const SWAY_DEGREES: float = 2.5
const SWAYS: float = 3.0
const STEER_FACTOR: float = 0.65
const MIN_SPEED: float = 18.0
## Más de frente que esto (seno del ángulo con el costado) es un choque.
const MAX_INTO: float = 0.6
## Velocidad con la que se aparta del borde de la rampa.
const PUSH_SPEED: float = 10.5
const LEAVE_SPEED: float = 3.0


## side es el lado donde está la rampa: 1 a la derecha, -1 a la izquierda.
static func begin(state: VehicleState, side: float) -> void:
	if state.tilt_ticks == 0:
		state.tilt_ticks = TICKS if side > 0.0 else -TICKS


static func advance(state: VehicleState) -> void:
	state.tilt_ticks -= signi(state.tilt_ticks)


## Al subir a la rampa las cuatro ruedas apoyan: se endereza enseguida.
static func finish(state: VehicleState) -> void:
	state.tilt_ticks = clampi(state.tilt_ticks, -int(FALL_TICKS), int(FALL_TICKS))


static func steer_factor(state: VehicleState) -> float:
	return STEER_FACTOR if state.tilt_ticks != 0 else 1.0


## Velocidad de giro añadida (rad/s).
static func yaw_rate(state: VehicleState) -> float:
	if state.tilt_ticks == 0:
		return 0.0
	var turns: float = TAU * SWAYS
	return deg_to_rad(SWAY_DEGREES) * turns / (TICKS * SimClock.TICK_DELTA) \
			* cos(turns * (absi(state.tilt_ticks) + 0.5) / TICKS)


## Inclinación en radianes; positiva levanta el lado derecho. weight interpola hacia el paso
## siguiente.
static func angle(tilt_ticks: int, weight: float = 0.0) -> float:
	if tilt_ticks == 0:
		return 0.0
	var left: float = maxf(0.0, absi(tilt_ticks) - weight)
	var amount: float = smoothstep(0.0, RISE_TICKS, TICKS - left) \
			* smoothstep(0.0, FALL_TICKS, left)
	return signf(tilt_ticks) * amount * deg_to_rad(ANGLE_DEGREES
			+ WOBBLE_DEGREES * sin(TAU * WOBBLES * left / TICKS))


## Tras tocar el costado de una rampa: true si es un roce, y entonces sigue a lo largo sin
## perder velocidad. velocity es la que traía.
static func graze(state: VehicleState, wall: SimHit, velocity: Vector3) -> bool:
	if wall.surface == null or not wall.surface.ramp or absf(wall.normal.y) > 0.5:
		return false
	var out := Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = flat.length()
	var into: float = -flat.dot(out)
	if speed < MIN_SPEED or into < 0.0 or into > speed * MAX_INTO:
		return false
	var along: Vector3 = (flat + out * into).normalized() * speed + out * LEAVE_SPEED
	state.linear_velocity = Vector3(along.x, state.linear_velocity.y, along.z)
	begin(state, -Basis(state.rotation).x.dot(out))
	return true
