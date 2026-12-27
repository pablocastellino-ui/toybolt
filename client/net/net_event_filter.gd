class_name NetEventFilter
extends RefCounted
## Evita repetir los hechos que la predicción ya mostró cuando llegan del servidor.

## Diferencia de pasos admitida entre lo predicho y lo confirmado.
const WINDOW: int = 30

var _shown: Array[RaceEvent] = []


## Recuerda un hecho mostrado por predicción.
func note(event: RaceEvent) -> void:
	_shown.append(event)
	while not _shown.is_empty() and event.tick - _shown[0].tick > WINDOW * 4:
		_shown.remove_at(0)


## Falso si ya se había mostrado.
func accept(event: RaceEvent) -> bool:
	for index: int in _shown.size():
		if _matches(_shown[index], event):
			_shown.remove_at(index)
			return false
	return true


## Si ya se avisó un choque de este par hace poco.
func collided(a: int, b: int, tick: int) -> bool:
	for event: RaceEvent in _shown:
		if event.type == RaceEvent.Type.COLLISION and tick - event.tick <= WINDOW \
				and _same_pair(event, a, b):
			return true
	return false


static func _matches(shown: RaceEvent, event: RaceEvent) -> bool:
	if shown.type != event.type or absi(shown.tick - event.tick) > WINDOW:
		return false
	if event.type == RaceEvent.Type.COLLISION:
		return _same_pair(shown, event.vehicle_id, event.other_id)
	if event.type == RaceEvent.Type.MOVABLE_HIT and shown.other_id != event.other_id:
		return false
	return shown.vehicle_id == event.vehicle_id and shown.powerup == event.powerup


static func _same_pair(event: RaceEvent, a: int, b: int) -> bool:
	return (event.vehicle_id == a and event.other_id == b) \
			or (event.vehicle_id == b and event.other_id == a)
