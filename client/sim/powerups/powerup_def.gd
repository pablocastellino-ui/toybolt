class_name PowerupDef
extends Resource
## Datos de un powerup. Cada kind tiene su comportamiento en sim/powerups.

enum Type { ATTACK, DEFENSE, MOBILITY, TRAP, SPECIAL }
enum Kind { GUIDED_MISSILE, ARMOR, ROCKET_BOOSTER, NAPALM, SMOKE_SCREEN, MACHINE_GUN, CANNON,
		COUNTERMEASURES, JUMP_JET, MINES, EMP, AIRSTRIKE }

@export var id: StringName
@export var type: Type = Type.ATTACK
@export var kind: Kind = Kind.GUIDED_MISSILE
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
## Distancia a la que deja la curva y va directo al objetivo; en la ametralladora, la distancia
## máxima de un objetivo.
@export var homing_distance: float = 0.0
## Caída del obús (u/s2) y ángulo inicial hacia arriba, en grados (solo autos).
@export var gravity: float = 0.0
@export var loft: float = 0.0
## Caída del obús disparado desde un avión o una nave; 0 usa gravity.
@export var air_gravity: float = 0.0

@export_group("Explosión")
## Daño en el centro de la explosión y alcance (RF-100).
@export var blast_damage: int = 0
@export var blast_radius: float = 0.0

@export_group("Ralentización")
## Factor de velocidad del afectado.
@export var speed_factor: float = 1.0
@export var effect_ticks: int = 0
## Pasos en los que la trampa no afecta a su dueño.
@export var owner_safe_ticks: int = 0


## Caída del obús según la categoría de quien lo dispara.
func gravity_for(category: VehicleState.Category) -> float:
	if category == VehicleState.Category.GROUND or air_gravity <= 0.0:
		return gravity
	return air_gravity


func allows(category: VehicleState.Category) -> bool:
	return categories & (1 << category) != 0
