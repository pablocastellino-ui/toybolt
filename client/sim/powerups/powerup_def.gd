class_name PowerupDef
extends Resource
## Datos de un powerup. Cada kind tiene su comportamiento en sim/powerups.

enum Type { ATTACK, DEFENSE, MOBILITY, TRAP, SPECIAL }
enum Kind { CORK_MISSILE, BUBBLE, TURBO_CELL, GLUE, SMOKE_TRAIL, BURST, RUBBER_BAND, MAGNET,
		SPRING, MARBLES, KITCHEN_TIMER, GIANT }

@export var id: StringName
@export var type: Type = Type.ATTACK
@export var kind: Kind = Kind.CORK_MISSILE
## Categorías que pueden recibirlo.
@export_flags("Auto", "Avión", "Nave") var categories: int = 7
## Duración del efecto, o vida del proyectil o de la trampa.
@export var duration_ticks: int = 0
@export var damage: int = 0
@export var radius: float = 0.0
## Admite dispararse hacia atrás (RF-17).
@export var aims_back: bool = false

@export_group("Emisión continua")
## Pasos que dura la emisión y pasos entre una nube o disparo y el siguiente.
@export var emit_ticks: int = 0
@export var emit_interval: int = 1

@export_group("Proyectil")
@export var speed: float = 0.0
## Distancia a la que deja la curva y va directo al objetivo; en la ráfaga, la distancia
## máxima de un objetivo.
@export var homing_distance: float = 0.0
## Rebotes contra el escenario antes de romperse.
@export var bounces: int = 0

@export_group("Ralentización")
## Factor de velocidad del afectado.
@export var speed_factor: float = 1.0
@export var effect_ticks: int = 0
## Pasos en los que la trampa no afecta a su dueño.
@export var owner_safe_ticks: int = 0


func allows(category: VehicleState.Category) -> bool:
	return categories & (1 << category) != 0
