class_name HeavyScaleVehicle
extends RigidBody3D

enum VehicleKind { CAR, AIRCRAFT, SHIP }

@export var vehicle_kind: VehicleKind = VehicleKind.CAR
@export var real_mass_kg: float = 1650.0 # Auto: 1200-2400 | Avion: 4500-85000+ | Nave: 15000-500000+
@export var thrust_force: float = 14500.0
@export var turn_torque: float = 9500.0
@export var linear_drag_coeff: float = 0.015
@export var angular_drag_coeff: float = 0.08
@export var low_cg_offset: Vector3 = Vector3(0.0, -0.28, 0.05)

## Suspension por rayos. Sin ruedas asignadas, el auto se mueve con fuerzas centrales.
@export_group("Suspension")
## Nodos con el pivote en el eje, en su altura de reposo. Las que estan delante del origen doblan.
@export var wheels: Array[Node3D] = []
@export var wheel_radius: float = 0.1024
## Cuanto se comprime el resorte con el peso del auto, en metros. Mas alto = mas blando.
@export var suspension_sag: float = 0.025
## 1.0 = sin rebote.
@export var suspension_damping: float = 0.45
## Coeficiente de agarre del neumatico.
@export var tire_grip: float = 1.1
## El eje trasero agarra un poco mas: evita trompos.
@export var rear_grip_factor: float = 1.15
@export var max_steer_degrees: float = 28.0
@export var steer_speed: float = 6.0

var _wheel_rest: PackedVector3Array = PackedVector3Array()
var _wheel_spin: PackedFloat32Array = PackedFloat32Array()
var _wheelbase: float = 0.0
var _steer: float = 0.0

func _ready() -> void:
	mass = real_mass_kg
	continuous_cd = true
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = low_cg_offset
	var front: float = 0.0
	var rear: float = 0.0
	for wheel: Node3D in wheels:
		var rest: Vector3 = to_local(wheel.global_position)
		_wheel_rest.append(rest)
		_wheel_spin.append(0.0)
		front = minf(front, rest.z)
		rear = maxf(rear, rest.z)
	_wheelbase = rear - front

func _physics_process(delta: float) -> void:
	var throttle := Input.get_axis("brake", "accelerate")
	var steer := Input.get_axis("steer_right", "steer_left")
	var pitch := Input.get_axis("pitch_down", "pitch_up")

	match vehicle_kind:
		VehicleKind.CAR:
			if wheels.is_empty():
				_apply_car_forces(throttle, steer, delta)
			else:
				_apply_wheel_forces(throttle, steer, delta)
		VehicleKind.AIRCRAFT:
			_apply_aircraft_forces(throttle, steer, pitch, delta)
		VehicleKind.SHIP:
			_apply_ship_forces(throttle, steer, pitch, delta)

func _apply_car_forces(throttle: float, steer: float, _delta: float) -> void:
	var forward := -global_transform.basis.z
	apply_central_force(forward * throttle * thrust_force)

	# Torque proporcional a velocidad para evitar giros en seco con 1.6+ toneladas
	var speed_factor := clampf(linear_velocity.length() / 12.0, 0.15, 1.0)
	apply_torque(Vector3.UP * steer * turn_torque * speed_factor)

	# Amortiguacion pasiva de derrape/inercia
	apply_central_force(-linear_velocity * linear_drag_coeff * mass)
	apply_torque(-angular_velocity * angular_drag_coeff * mass * 0.05)

func _apply_wheel_forces(throttle: float, steer: float, delta: float) -> void:
	var up: Vector3 = global_transform.basis.y
	var speed: float = linear_velocity.dot(-global_transform.basis.z)
	var gravity: float = get_gravity().length()
	_steer = move_toward(_steer, steer, steer_speed * delta)
	var steer_angle: float = _steer * _steer_limit(speed, gravity)

	var wheel_mass: float = mass / wheels.size()
	var stiffness: float = wheel_mass * gravity / suspension_sag
	var damping: float = 2.0 * suspension_damping * sqrt(stiffness * wheel_mass)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var center: Vector3 = to_global(center_of_mass)

	for index: int in wheels.size():
		var rest: Vector3 = _wheel_rest[index]
		var is_front: bool = rest.z < 0.0
		var angle: float = steer_angle if is_front else 0.0
		# El rayo sale un radio por encima del eje y llega hasta el resorte estirado.
		var from: Vector3 = to_global(rest) + up * wheel_radius
		var reach: float = wheel_radius * 2.0 + suspension_sag
		var query := PhysicsRayQueryParameters3D.create(from, from - up * reach, collision_mask,
				[get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		var compression: float = 0.0
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			var normal: Vector3 = hit["normal"]
			compression = reach - from.distance_to(point)
			var velocity: Vector3 = linear_velocity + angular_velocity.cross(point - center)
			var load_force: float = maxf(0.0,
					stiffness * compression - damping * velocity.dot(normal))
			var forward: Vector3 = (-global_transform.basis.z).rotated(up, angle) \
					.slide(normal).normalized()
			var side: Vector3 = forward.cross(normal)
			var tire: Vector2 = Vector2(_drive_force(throttle, velocity.dot(forward), delta),
					-velocity.dot(side) * wheel_mass / delta)
			# Circulo de friccion: acelerar o frenar a fondo resta agarre lateral.
			tire = tire.limit_length(load_force * tire_grip * (1.0 if is_front else rear_grip_factor))
			apply_force(normal * load_force + forward * tire.x + side * tire.y,
					point - global_position)
			_wheel_spin[index] = fposmod(
					_wheel_spin[index] + velocity.dot(forward) / wheel_radius * delta, TAU)
		_place_wheel(index, compression - suspension_sag, angle)

	apply_central_force(-linear_velocity * linear_drag_coeff * mass)

## Con velocidad, el volante gira solo lo que los neumaticos pueden sostener.
func _steer_limit(speed: float, gravity: float) -> float:
	var usable: float = atan(_wheelbase * tire_grip * gravity / maxf(speed * speed, 0.01))
	return minf(deg_to_rad(max_steer_degrees), usable)

## Fuerza de una rueda: motor, freno si va en sentido contrario al pedido, o marcha atras.
func _drive_force(throttle: float, speed: float, delta: float) -> float:
	var share: float = 1.0 / wheels.size()
	if throttle * speed < 0.0:
		var stop: float = absf(speed) * mass * share / delta
		return -signf(speed) * minf(stop, absf(throttle) * mass * share * tire_grip * 9.81)
	return throttle * thrust_force * share * (1.0 if throttle > 0.0 else 0.5)

func _place_wheel(index: int, lift: float, angle: float) -> void:
	var wheel: Node3D = wheels[index]
	var basis_local := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -_wheel_spin[index])
	wheel.global_transform = global_transform * Transform3D(basis_local,
			_wheel_rest[index] + Vector3.UP * lift)

func _apply_aircraft_forces(throttle: float, yaw_roll: float, pitch: float, _delta: float) -> void:
	var basis := global_transform.basis
	var forward := -basis.z
	var speed := linear_velocity.length()

	apply_central_force(forward * maxf(throttle, 0.0) * thrust_force)
	var lift_mag := clampf(speed / 45.0, 0.0, 1.25) * mass * 9.81
	apply_central_force(Vector3.UP * lift_mag)

	var authority := clampf(speed / 25.0, 0.1, 1.0)
	apply_torque(basis.x * pitch * turn_torque * authority)
	apply_torque(basis.z * yaw_roll * turn_torque * 0.8 * authority)

func _apply_ship_forces(throttle: float, yaw: float, pitch: float, _delta: float) -> void:
	var basis := global_transform.basis
	apply_central_force(-basis.z * throttle * thrust_force)
	apply_torque(basis.y * yaw * turn_torque * 1.3)
	apply_torque(basis.x * pitch * turn_torque * 0.7)
	apply_central_force(-linear_velocity * linear_drag_coeff * 0.35 * mass)