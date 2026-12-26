class_name VehicleTuning
extends Resource
## Valores de manejo de una categoría. Las estadísticas de 1 a 10 se interpolan
## entre los extremos, pasando por el valor de la estadística 5.

@export var category: VehicleState.Category = VehicleState.Category.GROUND

@export_group("Estadísticas (valor para 1, 5 y 10)")
@export var max_speed: Vector3 = Vector3(29.2, 30.0, 31.0)
@export var acceleration: Vector3 = Vector3(16.0, 24.0, 34.0)
## Radianes por segundo.
@export var turn_rate: Vector3 = Vector3(1.6, 2.2, 2.9)

## Masa que se usa en los choques, según la estadística de peso.
@export var mass: Vector3 = Vector3(1.0, 2.0, 3.5)

@export_group("Choques")
## Cada vehículo se aproxima con dos esferas sobre su eje.
@export var body_radius: float = 0.85
@export var body_half_length: float = 0.6
## Cambio de velocidad máximo que produce un choque.
@export var max_impulse: float = 14.0
@export var restitution: float = 0.3
## Rapidez con la que se disipa el empuje de un choque en el aire (1/s).
@export var knock_decay: float = 4.0

@export_group("Común")
@export var gravity: float = 60.0
@export var collision_radius: float = 0.95
## Altura del centro sobre el suelo en reposo.
@export var ride_height: float = 1.15
@export var brake_deceleration: float = 45.0
## Cuánto se endereza el rumbo al rozar una pared (rad/s).
@export var wall_align_rate: float = 2.5

@export_group("Terrestre")
@export var wheel_half_width: float = 0.75
@export var wheel_half_length: float = 1.05
@export var suspension_stiffness: float = 300.0
@export var suspension_damping: float = 28.0
## Margen de extensión en el que las ruedas todavía apoyan.
@export var suspension_reach: float = 0.25
@export var reverse_speed: float = 10.0
@export var coast_deceleration: float = 9.0
@export var overspeed_deceleration: float = 14.0
@export var grip: float = 9.0
## Parte de la velocidad lateral perdida que vuelve hacia el frente (0 a 1).
@export var grip_speed_retention: float = 0.85
@export var steer_response: float = 14.0
## Velocidad a partir de la cual se gira con toda la maniobra.
@export var full_steer_speed: float = 10.0
## Factor de giro a velocidad máxima.
@export var high_speed_turn_factor: float = 0.8
@export var align_rate: float = 12.0
@export var air_align_rate: float = 2.0
@export var air_turn_factor: float = 0.35

@export_group("Derrape y turbo")
@export var drift_grip: float = 3.2
@export var drift_turn_factor: float = 1.35
@export var drift_min_speed: float = 12.0
@export var drift_min_ticks: int = 30
@export var drift_full_ticks: int = 90
@export var turbo_min_ticks: int = 36
@export var turbo_max_ticks: int = 120
@export var turbo_speed_factor: float = 1.3
@export var turbo_acceleration: float = 40.0

@export_group("Aéreo")
## Fracción de la velocidad máxima que nunca se pierde.
@export var min_speed_factor: float = 0.55
@export var max_pitch_degrees: float = 45.0
@export var pitch_rate_degrees: float = 110.0
@export var bank_degrees: float = 35.0
@export var bank_response: float = 7.0
@export var yaw_response: float = 9.0
## Ancho de la franja en la que el corredor empuja hacia adentro.
@export var corridor_soft_margin: float = 3.0
@export var corridor_push: float = 10.0
@export var corridor_steer_rate: float = 2.5
## Cuánto se desvía el rumbo al chocar un obstáculo (rad/s).
@export var obstacle_deflect_rate: float = 6.0
## Altura de salida y reaparición sobre la curva.
@export var flight_height: float = 8.0


func max_speed_for(stats: VehicleStats) -> float:
	return _interpolate(max_speed, stats.speed)


func min_speed_for(stats: VehicleStats) -> float:
	return max_speed_for(stats) * min_speed_factor


func acceleration_for(stats: VehicleStats) -> float:
	return _interpolate(acceleration, stats.acceleration)


func turn_rate_for(stats: VehicleStats) -> float:
	return _interpolate(turn_rate, stats.handling)


func mass_for(stats: VehicleStats) -> float:
	return _interpolate(mass, stats.weight)


static func _interpolate(values: Vector3, stat: int) -> float:
	if stat <= 5:
		return lerpf(values.x, values.y, (stat - 1) / 4.0)
	return lerpf(values.y, values.z, (stat - 5) / 5.0)
