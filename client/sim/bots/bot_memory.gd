class_name BotMemory
extends RefCounted
## Memoria de un bot. Forma parte del estado de la carrera.

var rng_state: int = 0
## Carril preferido respecto de la curva central.
var lane: float = 0.0
var line_error: float = 0.0
## Carril elegido en la última decisión.
var lateral: float = 0.0
## Altura de vuelo deseada (solo aire y espacio); -1 sin decidir.
var height: float = -1.0
## Pasos desde el último cambio de altura.
var height_ticks: int = 0
var slow_ticks: int = 0
var reverse_ticks: int = 0
var best_checkpoint: int = 0
var idle_ticks: int = 0
## Pasos desde que hay ocasión de usar el powerup; -1 sin ocasión.
var ready_ticks: int = -1
var held_ticks: int = 0
var press: bool = false
## El uso pedido va hacia atrás.
var aim_back: bool = false
## Arena: qué persigue (BotArena.Goal), a quién o qué, y dónde está.
var goal: int = 0
var goal_id: int = -1
var goal_point: Vector3 = Vector3.ZERO
## Pasos sin acercarse al objetivo y menor distancia lograda.
var goal_ticks: int = 0
var goal_best: float = 0.0
## Objetivo descartado por no alcanzarlo, y pasos que sigue descartado.
var ignored_goal: int = -1
var ignored_ticks: int = 0
## Rumbo elegido en planta y parte del camino que tiene libre (0 a 1).
var course: Vector3 = Vector3.ZERO
var clearance: float = 1.0
## Retrocesos seguidos, y lugar y pasos desde los que se mide si avanza.
var tries: int = 0
var anchor: Vector3 = Vector3.ZERO
var anchor_ticks: int = 0
## Lugar desde el que se mide si quedó trabado contra algo.
var blocked_at: Vector3 = Vector3.ZERO


func duplicate_state() -> BotMemory:
	var copy := BotMemory.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			copy.set(name, get(name))
	return copy
