extends Camera3D
## Cámara trasera suave que no atraviesa la geometría.

const CAMERA_RADIUS: float = 0.6
const SMOOTHING: float = 10.0
## El campo de visión se abre con la velocidad (u/s).
const FOV: Vector2 = Vector2(70.0, 82.0)
const FOV_SPEED: Vector2 = Vector2(45.0, 90.0)
const FOV_SMOOTHING: float = 4.0
## Cuánto se aleja por cada tamaño de más del vehículo: con el doble, una vez y media.
const SIZE_ZOOM: float = 0.5
## Altura del centro de un auto sobre el suelo, que crece con él.
const GROUND_CENTRE: float = 1.15

var _heading: Vector3 = Vector3.FORWARD
var _distance: float = 9.0
var _height: float = 3.6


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
	_place(target.origin, _heading, world)


func follow(target: Transform3D, look_back: bool, world: SimWorld, delta: float,
		speed: float = 0.0, size: float = 1.0,
		category: VehicleState.Category = VehicleState.Category.GROUND) -> void:
	var lens: Vector2 = _fov_range()
	fov = lerpf(fov, remap(clampf(speed, FOV_SPEED.x, FOV_SPEED.y), FOV_SPEED.x, FOV_SPEED.y,
			lens.x, lens.y), 1.0 - exp(-FOV_SMOOTHING * delta))
	var weight: float = 1.0 - exp(-SMOOTHING * delta)
	var forward: Vector3 = _flat_forward(target.basis)
	# Casi iguales o casi opuestos no tienen un eje de giro preciso.
	var turns: bool = _heading.dot(forward) > -0.99 \
			and _heading.distance_squared_to(forward) > 0.000001
	_heading = _heading.slerp(forward, weight).normalized() if turns else forward
	var heading: Vector3 = -_heading if look_back else _heading
	var rise: float = GROUND_CENTRE * (size - 1.0) \
			if category == VehicleState.Category.GROUND else 0.0
	_place(target.origin, heading, world, 1.0 + (size - 1.0) * SIZE_ZOOM, rise)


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


## El barrido sale siempre del centro sin agrandar, que está libre: no se cruza un techo.
func _place(origin: Vector3, heading: Vector3, world: SimWorld, zoom: float = 1.0,
		rise: float = 0.0) -> void:
	var from: Vector3 = origin + Vector3.UP * 0.8
	var centre: Vector3 = origin + Vector3.UP * rise
	var motion: Vector3 = centre - heading * _distance * zoom * _pull_back() \
			+ Vector3.UP * _height * zoom * _lift() - from
	var hit: SimHit = world.sweep_sphere(from, motion, CAMERA_RADIUS)
	global_position = from + motion * (hit.fraction if hit.hit else 1.0)
	look_at(centre + heading * _look_ahead() * zoom + Vector3.UP * 0.6 * zoom, Vector3.UP)


static func _flat_forward(basis: Basis) -> Vector3:
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z)
	return forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
