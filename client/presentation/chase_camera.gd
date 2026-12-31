extends Camera3D
## Cámara trasera suave que no atraviesa la geometría.

const CAMERA_RADIUS: float = 0.6
const SMOOTHING: float = 10.0
## El campo de visión se abre con la intensidad de velocidad (speed_feel.gd): en reposo y a la
## velocidad máxima. Con el impulsor sigue abriéndose.
const FOV: Vector2 = Vector2(70.0, 86.0)
const TURBO_FOV: float = 0.8
## Cuánto se acerca al abrir el campo para que el vehículo no se achique (1 lo compensa del todo).
const FOV_COMPENSATION: float = 0.7
## Vibración (u) a la velocidad máxima: autos, aviones y naves.
const SHAKE: Array[float] = [0.05, 0.025, 0.006]
const SHAKE_HERTZ: float = 13.0
## Cuánto se queda atrás al acelerar y se adelanta al frenar (u por intensidad/s) y sus topes.
const LAG: float = 0.9
const LAG_LIMIT: Vector2 = Vector2(-0.6, 0.9)
const LAG_RESPONSE: float = 5.0

## Ajuste «Efecto de velocidad» (0 a 1): apertura, vibración y retraso.
var strength: float = 1.0
## Cortes de cámara desde el inicio: el desenfoque no barre a través de ellos.
var cuts: int = 0

var _heading: Vector3 = Vector3.FORWARD
var _distance: float = 9.0
var _height: float = 3.6
var _intensity: float = 0.0
var _lag: float = 0.0
## Factor sobre la distancia y la altura según el campo de visión.
var _approach: float = 1.0
var _noise: FastNoiseLite = FastNoiseLite.new()
var _shake_time: float = 0.0
var _looking_back: bool = false


func _init() -> void:
	fov = _fov_range().x
	far = 1500.0
	current = true


## Coloca la cámara sin suavizado.
func snap(target: Transform3D, category: VehicleState.Category, world: SimWorld) -> void:
	match category:
		VehicleState.Category.AIR:
			_distance = 10.0
			_height = 3.0
		VehicleState.Category.SPACE:
			# La nave flota: la cámara sube menos sobre ella para ver su sombra y el piso.
			_distance = 9.0
			_height = 3.7
		_:
			_distance = 8.0
			_height = 4.6
	_heading = _flat_forward(target.basis)
	_intensity = 0.0
	_lag = 0.0
	_approach = 1.0
	_looking_back = false
	cuts += 1
	fov = _fov_range().x
	_place(target.origin, _heading, world)


## `intensity` es la de speed_feel.gd; `ground` gradúa la vibración según el apoyo y el piso.
func follow(target: Transform3D, look_back: bool, world: SimWorld, delta: float,
		intensity: float = 0.0,
		category: VehicleState.Category = VehicleState.Category.GROUND,
		ground: float = 1.0) -> void:
	var lens: Vector2 = _fov_range()
	var shown: float = intensity * strength
	fov = lerpf(lens.x, lens.y, minf(shown, 1.0)) \
			+ (lens.y - lens.x) * TURBO_FOV * maxf(shown - 1.0, 0.0)
	_approach = pow(tan(deg_to_rad(lens.x * 0.5)) / tan(deg_to_rad(fov * 0.5)), FOV_COMPENSATION)
	if delta > 0.0:
		var push: float = clampf((intensity - _intensity) / delta * LAG, LAG_LIMIT.x, LAG_LIMIT.y)
		_lag = lerpf(_lag, push * strength, 1.0 - exp(-LAG_RESPONSE * delta))
	_intensity = intensity
	var weight: float = 1.0 - exp(-SMOOTHING * delta)
	var forward: Vector3 = _flat_forward(target.basis)
	# Casi iguales o casi opuestos no tienen un eje de giro preciso.
	var turns: bool = _heading.dot(forward) > -0.99 \
			and _heading.distance_squared_to(forward) > 0.000001
	_heading = _heading.slerp(forward, weight).normalized() if turns else forward
	var heading: Vector3 = -_heading if look_back else _heading
	if look_back != _looking_back:
		_looking_back = look_back
		cuts += 1
	_place(target.origin, heading, world)
	_shake(shown, category, ground, delta)


# Ruido continuo, no al azar en cada fotograma.
func _shake(intensity: float, category: VehicleState.Category, ground: float,
		delta: float) -> void:
	_shake_time += delta * SHAKE_HERTZ * (1.0 + 0.3 * intensity)
	var amplitude: float = SHAKE[category] * intensity * ground
	if amplitude <= 0.0:
		return
	global_position += global_basis.x * _noise.get_noise_1d(_shake_time * 30.0) * amplitude \
			+ global_basis.y * _noise.get_noise_1d(_shake_time * 30.0 + 977.0) * amplitude


## Campo de visión en reposo (x) y a toda velocidad (y). Lo redefine la cámara macro.
func _fov_range() -> Vector2:
	return FOV


## Factor sobre la distancia de la categoría.
func _pull_back() -> float:
	return 1.0


## Factor sobre la altura de la categoría.
func _lift() -> float:
	return 1.0


## Cuánto se mira por delante del vehículo.
func _look_ahead() -> float:
	return 4.0


func _place(origin: Vector3, heading: Vector3, world: SimWorld) -> void:
	var from: Vector3 = origin + Vector3.UP * 0.8
	var motion: Vector3 = origin - heading * (_distance * _pull_back() * _approach + _lag) \
			+ Vector3.UP * _height * _lift() * _approach - from
	var hit: SimHit = world.sweep_sphere(from, motion, CAMERA_RADIUS)
	global_position = from + motion * (hit.fraction if hit.hit else 1.0)
	look_at(origin + heading * _look_ahead() + Vector3.UP * 0.6, Vector3.UP)


static func _flat_forward(basis: Basis) -> Vector3:
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z)
	return forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
