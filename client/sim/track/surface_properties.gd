class_name SurfaceProperties
extends Resource
## Factores de una superficie respecto de la superficie dura.

enum Type { HARD, CARPET }

@export var type: Type = Type.HARD
@export var grip: float = 1.0
@export var max_speed: float = 1.0
@export var braking: float = 1.0
## Rampa o salto: rozarla de costado pone al auto en dos ruedas (Tilt).
@export var ramp: bool = false
