class_name TrackDefinition
extends RefCounted
## Datos de una pista que usa la simulación.

## Curva central cerrada: el último punto repite el primero.
var curve: Curve3D
var half_width: float = 8.0
var corridor_half_width: float = 8.0
## Alturas del corredor de vuelo respecto de la curva.
var corridor_min_height: float = 6.5
var corridor_max_height: float = 18.0
var spawns: Array[Transform3D] = []
## Por debajo de esta altura el vehículo reaparece.
var fall_height: float = -15.0


func length() -> float:
	return curve.get_baked_length()


func closest_offset(position: Vector3) -> float:
	return curve.get_closest_offset(position)


func point_at(offset: float) -> Vector3:
	return curve.sample_baked(fposmod(offset, length()))


func direction_at(offset: float) -> Vector3:
	var step: Vector3 = point_at(offset + 0.5) - point_at(offset - 0.5)
	return step.normalized() if step.length_squared() > 0.000001 else Vector3.FORWARD
