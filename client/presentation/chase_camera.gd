extends Camera3D
## Cámara trasera suave que no atraviesa la geometría.

const CAMERA_RADIUS: float = 0.6
const SMOOTHING: float = 10.0
## El campo de visión se abre con la velocidad (u/s).
const FOV: Vector2 = Vector2(70.0, 82.0)
const FOV_SPEED: Vector2 = Vector2(45.0, 90.0)
const FOV_SMOOTHING: float = 4.0

var _heading: Vector3 = Vector3.FORWARD
var _distance: float = 9.0
var _height: float = 3.6


func _init() -> void:
	fov = FOV.x
	far = 1500.0
	current = true


## Coloca la cámara sin suavizado.
func snap(target: Transform3D, category: VehicleState.Category, world: SimWorld) -> void:
	var air: bool = category == VehicleState.Category.AIR
	_distance = 10.0 if air else 8.0
	_height = 3.0 if air else 4.6
	_heading = _flat_forward(target.basis)
	_place(target.origin, _heading, world)


func follow(target: Transform3D, look_back: bool, world: SimWorld, delta: float,
		speed: float = 0.0) -> void:
	fov = lerpf(fov, remap(clampf(speed, FOV_SPEED.x, FOV_SPEED.y), FOV_SPEED.x, FOV_SPEED.y,
			FOV.x, FOV.y), 1.0 - exp(-FOV_SMOOTHING * delta))
	var weight: float = 1.0 - exp(-SMOOTHING * delta)
	var forward: Vector3 = _flat_forward(target.basis)
	_heading = _heading.slerp(forward, weight).normalized() \
			if _heading.dot(forward) > -0.99 else forward
	var heading: Vector3 = -_heading if look_back else _heading
	_place(target.origin, heading, world)


func _place(origin: Vector3, heading: Vector3, world: SimWorld) -> void:
	var from: Vector3 = origin + Vector3.UP * 0.8
	var motion: Vector3 = origin - heading * _distance + Vector3.UP * _height - from
	var hit: SimHit = world.sweep_sphere(from, motion, CAMERA_RADIUS)
	global_position = from + motion * (hit.fraction if hit.hit else 1.0)
	look_at(origin + heading * 4.0 + Vector3.UP * 0.6, Vector3.UP)


static func _flat_forward(basis: Basis) -> Vector3:
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z)
	return forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
