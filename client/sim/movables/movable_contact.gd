class_name MovableContact
extends RefCounted
## Contacto entre un cuerpo y otro, o el escenario (b nulo).

const BOUNCE_SPEED: float = 6.0

var a: MovableBody
var b: MovableBody
var arm_a: Vector3
var arm_b: Vector3
## Apunta hacia a.
var normal: Vector3
## Penetración; negativa si todavía hay un hueco.
var depth: float
var friction: float
var target: float
var tangent_1: Vector3
var tangent_2: Vector3
var push_n: float = 0.0
var push_1: float = 0.0
var push_2: float = 0.0

# Por dirección (normal y dos tangentes), precalculado para que solve() no haga
# llamadas: brazo × dirección, cambio de giro por unidad de impulso y masa efectiva.
var _arm_n: Vector3
var _arm_1: Vector3
var _arm_2: Vector3
var _spin_n: Vector3
var _spin_1: Vector3
var _spin_2: Vector3
var _arm_bn: Vector3
var _arm_b1: Vector3
var _arm_b2: Vector3
var _spin_bn: Vector3
var _spin_b1: Vector3
var _spin_b2: Vector3
var _mass_n: float
var _mass_1: float
var _mass_2: float


func _init(body_a: MovableBody, body_b: MovableBody, point: Vector3, contact_normal: Vector3,
		contact_depth: float) -> void:
	a = body_a
	b = body_b
	normal = contact_normal
	depth = contact_depth
	var arm_a: Vector3 = point - a.state.position
	var arm_b := Vector3.ZERO
	friction = a.def.friction
	var bounce: float = a.def.restitution
	if b != null:
		arm_b = point - b.state.position
		friction = sqrt(friction * b.def.friction)
		bounce = maxf(bounce, b.def.restitution)
	tangent_1 = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.7 else Vector3.UP).normalized()
	tangent_2 = normal.cross(tangent_1)
	_prepare(arm_a, arm_b)
	var speed: float = normal_speed()
	# Con hueco se permite acercarse justo hasta tocar.
	target = minf(depth, 0.0) * SimClock.TICK_RATE
	if speed < -BOUNCE_SPEED and speed < target:
		target = -speed * bounce


func _prepare(arm_a: Vector3, arm_b: Vector3) -> void:
	_arm_n = arm_a.cross(normal)
	_arm_1 = arm_a.cross(tangent_1)
	_arm_2 = arm_a.cross(tangent_2)
	_spin_n = a.inv_inertia * _arm_n
	_spin_1 = a.inv_inertia * _arm_1
	_spin_2 = a.inv_inertia * _arm_2
	var linear: float = a.inv_mass
	if b != null:
		_arm_bn = arm_b.cross(normal)
		_arm_b1 = arm_b.cross(tangent_1)
		_arm_b2 = arm_b.cross(tangent_2)
		_spin_bn = b.inv_inertia * _arm_bn
		_spin_b1 = b.inv_inertia * _arm_b1
		_spin_b2 = b.inv_inertia * _arm_b2
		linear += b.inv_mass
	_mass_n = 1.0 / (linear + _arm_n.dot(_spin_n) + _arm_bn.dot(_spin_bn))
	_mass_1 = 1.0 / (linear + _arm_1.dot(_spin_1) + _arm_b1.dot(_spin_b1))
	_mass_2 = 1.0 / (linear + _arm_2.dot(_spin_2) + _arm_b2.dot(_spin_b2))


## Velocidad de separación en el contacto.
func normal_speed() -> float:
	var speed: float = normal.dot(a.state.linear_velocity) + _arm_n.dot(a.state.angular_velocity)
	if b != null:
		speed -= normal.dot(b.state.linear_velocity) + _arm_bn.dot(b.state.angular_velocity)
	return speed


func solve() -> void:
	var first: MovableState = a.state
	var velocity: Vector3 = first.linear_velocity
	var spin: Vector3 = first.angular_velocity
	var other: MovableState = null
	var other_velocity := Vector3.ZERO
	var other_spin := Vector3.ZERO
	if b != null:
		other = b.state
		other_velocity = other.linear_velocity
		other_spin = other.angular_velocity
	var speed: float = normal.dot(velocity - other_velocity) + _arm_n.dot(spin) \
			- _arm_bn.dot(other_spin)
	var total: float = push_n + (target - speed) * _mass_n
	if total < 0.0:
		total = 0.0
	var delta: float = total - push_n
	push_n = total
	velocity += normal * (delta * a.inv_mass)
	spin += _spin_n * delta
	if other != null:
		other_velocity -= normal * (delta * b.inv_mass)
		other_spin -= _spin_bn * delta
	var next_1: float = push_1 - (tangent_1.dot(velocity - other_velocity) + _arm_1.dot(spin)
			- _arm_b1.dot(other_spin)) * _mass_1
	var next_2: float = push_2 - (tangent_2.dot(velocity - other_velocity) + _arm_2.dot(spin)
			- _arm_b2.dot(other_spin)) * _mass_2
	# Cono de Coulomb: la fricción no supera al impulso normal por el coeficiente.
	var length: float = sqrt(next_1 * next_1 + next_2 * next_2)
	var limit: float = friction * total
	if length > limit:
		next_1 *= limit / length
		next_2 *= limit / length
	var delta_1: float = next_1 - push_1
	var delta_2: float = next_2 - push_2
	push_1 = next_1
	push_2 = next_2
	var slide: Vector3 = tangent_1 * delta_1 + tangent_2 * delta_2
	first.linear_velocity = velocity + slide * a.inv_mass
	first.angular_velocity = spin + _spin_1 * delta_1 + _spin_2 * delta_2
	if other != null:
		other.linear_velocity = other_velocity - slide * b.inv_mass
		other.angular_velocity = other_spin - _spin_b1 * delta_1 - _spin_b2 * delta_2
