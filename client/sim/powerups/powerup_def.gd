class_name PowerupDef
extends Resource
## Datos de un powerup. Cada kind tiene su comportamiento en sim/powerups.

enum Type { ATTACK, DEFENSE, MOBILITY, TRAP, SPECIAL }
enum Kind { CORK_MISSILE, BUBBLE, TURBO_CELL, GLUE }

@export var id: StringName
@export var type: Type = Type.ATTACK
@export var kind: Kind = Kind.CORK_MISSILE
## Duración del efecto, o vida del proyectil o de la trampa.
@export var duration_ticks: int = 0
@export var damage: int = 0
@export var radius: float = 0.0

@export_group("Proyectil")
@export var speed: float = 0.0
## Distancia a la que deja la curva y va directo al objetivo.
@export var homing_distance: float = 0.0

@export_group("Ralentización")
## Factor de velocidad del afectado.
@export var speed_factor: float = 1.0
@export var effect_ticks: int = 0
## Pasos en los que la trampa no afecta a su dueño.
@export var owner_safe_ticks: int = 0
