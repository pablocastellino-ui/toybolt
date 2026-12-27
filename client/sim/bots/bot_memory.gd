class_name BotMemory
extends RefCounted
## Memoria de un bot. Forma parte del estado de la carrera.

var rng_state: int = 0
## Carril preferido respecto de la curva central.
var lane: float = 0.0
var line_error: float = 0.0
## Carril elegido en la última decisión.
var lateral: float = 0.0
## Nivel de vuelo deseado (solo aire); -1 sin decidir.
var level: int = -1
## Pasos desde el último cambio de nivel.
var level_ticks: int = 0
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


func duplicate_state() -> BotMemory:
	var copy := BotMemory.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			copy.set(name, get(name))
	return copy
