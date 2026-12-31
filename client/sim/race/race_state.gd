class_name RaceState
extends RefCounted

enum Phase { WAITING, COUNTDOWN, RUNNING, FINISHED }

var tick: int = 0
var phase: Phase = Phase.WAITING
var vehicles: Array[VehicleState] = []
## Estado del generador de la carrera.
var rng_state: int = 0
## Paso en que vence la cuenta tras la primera llegada; -1 si no corre.
var finish_deadline: int = -1
## Pasos que faltan para que reaparezca cada cápsula; 0 si está disponible.
var capsule_ticks: PackedInt32Array = PackedInt32Array()
var missiles: Array[MissileState] = []
var hazards: Array[HazardPatch] = []
## Obstáculos sueltos, en el orden de TrackDefinition.movables.
var movables: Array[MovableState] = []
## Paso del último aviso de choque por pareja (vehículo * 1024 + obstáculo).
var movable_hits: Dictionary[int, int] = {}
var next_missile_id: int = 0
## Memoria de los bots, por id de vehículo.
var bots: Dictionary[int, BotMemory] = {}


func duplicate_state() -> RaceState:
	var copy := RaceState.new()
	copy.tick = tick
	copy.phase = phase
	for vehicle: VehicleState in vehicles:
		copy.vehicles.append(vehicle.duplicate_state())
	copy.rng_state = rng_state
	copy.finish_deadline = finish_deadline
	copy.capsule_ticks = capsule_ticks.duplicate()
	for missile: MissileState in missiles:
		copy.missiles.append(missile.duplicate_state())
	for patch: HazardPatch in hazards:
		copy.hazards.append(patch.duplicate_state())
	for movable: MovableState in movables:
		copy.movables.append(movable.duplicate_state())
	copy.movable_hits = movable_hits.duplicate()
	copy.next_missile_id = next_missile_id
	for id: int in bots:
		copy.bots[id] = bots[id].duplicate_state()
	return copy


## SHA-256 del estado. Todo campo nuevo debe agregarse aquí.
func digest() -> String:
	var values: Array = [tick, phase, rng_state, finish_deadline, capsule_ticks,
			next_missile_id]
	for vehicle: VehicleState in vehicles:
		_append(values, vehicle)
	values.append(missiles.size())
	for missile: MissileState in missiles:
		_append(values, missile)
	values.append(hazards.size())
	for patch: HazardPatch in hazards:
		_append(values, patch)
	values.append(movables.size())
	for movable: MovableState in movables:
		_append(values, movable)
	var hit_keys: Array = movable_hits.keys()
	hit_keys.sort()
	for key: int in hit_keys:
		values.append(key)
		values.append(movable_hits[key])
	# El orden de inserción cambia al alternar entre bot y jugador.
	var bot_ids: Array = bots.keys()
	bot_ids.sort()
	for id: int in bot_ids:
		values.append(id)
		_append(values, bots[id])
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(values))
	return context.finish().hex_encode()


# Todas las variables del script, para que un campo nuevo no quede fuera.
static func _append(values: Array, item: Object) -> void:
	for property: Dictionary in item.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values.append(item.get(property["name"]))
