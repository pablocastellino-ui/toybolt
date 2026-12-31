class_name SurfaceProperties
extends Resource
## Factores de una superficie respecto de la superficie dura.

enum Type { HARD, CARPET }

@export var type: Type = Type.HARD
@export var grip: float = 1.0
@export var max_speed: float = 1.0
@export var braking: float = 1.0
## Cuánto dobla el auto sobre ella.
@export var turn: float = 1.0
## Cuánto más rápido frena quien entra por encima del tope de la superficie.
@export var drag: float = 1.0
## Lámina puesta sobre otro piso: basta con que la pise una rueda para que mande.
@export var overlay: bool = false
## Rampa o salto: rozarla de costado pone al auto en dos ruedas (Tilt).
@export var ramp: bool = false
## Velocidad máxima hacia arriba sobre ella (u/s), para que no catapulte; 0, sin tope.
@export var lift: float = 0.0
