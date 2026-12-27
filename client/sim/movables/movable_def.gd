class_name MovableDef
extends Resource
## Datos de un tipo de obstáculo suelto (RF-86). Medidas en u.

enum Shape { BOX, CYLINDER, SPHERE }

@export var id: StringName
@export var shape: Shape = Shape.BOX
## Diámetro o ancho, alto y fondo. El eje del cilindro es la Y local.
@export var size: Vector3 = Vector3.ONE
@export var mass: float = 1.0
@export var friction: float = 0.5
@export var restitution: float = 0.2
## Frenado al rodar, en u/s².
@export var rolling_friction: float = 0.0
## Fracción de velocidad perdida por segundo.
@export var linear_damping: float = 0.05
@export var angular_damping: float = 0.1
