class_name MovableImpact
extends RefCounted
## Efecto de los obstáculos sobre un vehículo en un paso.

var hit: bool = false
## Cambio de velocidad que debe sumar el vehículo.
var velocity_change: Vector3 = Vector3.ZERO
## Separación del vehículo cuando el obstáculo no tiene a dónde ir.
var position_correction: Vector3 = Vector3.ZERO
## Datos del choque más fuerte, para el evento.
var closing_speed: float = 0.0
var point: Vector3 = Vector3.ZERO
var movable_id: int = -1
