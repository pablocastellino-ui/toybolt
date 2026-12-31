class_name NetPredictStats
extends RefCounted
## Medidas de la predicción (prueba técnica P2).

## Cambio de posición dibujada que se considera una corrección visible.
const VISIBLE: float = 0.3

var running_ticks: int = 0
## Pasos repetidos del vehículo propio por superar el umbral.
var corrections: int = 0
var corrections_contact: int = 0
var visible: int = 0
var visible_contact: int = 0
## Saltos inmediatos (más de NetSmoothing.SNAP_DISTANCE) del propio y de rivales; aparte, los de reaparición.
var own_snaps: int = 0
var rival_snaps: int = 0
var respawn_snaps: int = 0
## Saltos al volver a partir del servidor (reconexión o salto de reloj).
var resync_snaps: int = 0
## Error propio en cada estado, sin y con un choque cercano.
var own_errors: PackedFloat32Array = PackedFloat32Array()
var own_errors_contact: PackedFloat32Array = PackedFloat32Array()
var rival_errors: PackedFloat32Array = PackedFloat32Array()
var rival_resimulations: int = 0
## Obstáculos sueltos corregidos con el servidor y tamaño del ajuste (u).
var movable_errors: PackedFloat32Array = PackedFloat32Array()
## Coste de cada actualización, en microsegundos.
var update_usec: PackedInt32Array = PackedInt32Array()


func own_error(error: float, contact: bool) -> void:
	if contact:
		own_errors_contact.append(error)
	else:
		own_errors.append(error)


func correction(shift: float, contact: bool) -> void:
	corrections += 1
	corrections_contact += int(contact)
	if shift > VISIBLE:
		visible += 1
		visible_contact += int(contact)


func snap(own: bool, respawn: bool) -> void:
	if respawn:
		respawn_snaps += 1
	elif own:
		own_snaps += 1
	else:
		rival_snaps += 1


func report() -> Dictionary:
	var minutes: float = maxf(running_ticks / (60.0 * SimClock.TICK_RATE), 0.001)
	var usec := PackedFloat32Array()
	for value: int in update_usec:
		usec.append(value / 1000.0)
	return {
		"minutes": snappedf(minutes, 0.01),
		"corrections": corrections,
		"corrections_contact": corrections_contact,
		"visible": visible,
		"visible_contact": visible_contact,
		"own_snaps": own_snaps,
		"rival_snaps": rival_snaps,
		"respawn_snaps": respawn_snaps,
		"resync_snaps": resync_snaps,
		"own_error": summary(own_errors),
		"own_error_contact": summary(own_errors_contact),
		"rival_error": summary(rival_errors),
		"rival_resimulations": rival_resimulations,
		"movable_error": summary(movable_errors),
		"update_ms": summary(usec),
	}


## {count, mean, p99, max}
static func summary(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {"count": 0, "mean": 0.0, "p99": 0.0, "max": 0.0}
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var total: float = 0.0
	for value: float in sorted:
		total += value
	return {"count": sorted.size(), "mean": snappedf(total / sorted.size(), 0.0001),
			"p99": snappedf(sorted[int((sorted.size() - 1) * 0.99)], 0.0001),
			"max": snappedf(sorted[sorted.size() - 1], 0.0001)}
