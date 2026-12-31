extends "res://presentation/toy_model.gd"
## Avión: fuselaje con alas, vidrio y una hélice por motor.

## Eje de cada hélice respecto del centro del vehículo.
var hubs: Array[Vector3] = []
## Encastre del soporte de exhibición, en la panza.
var socket: Vector3 = Vector3.ZERO
## Punta del ala derecha, en el borde de fuga; la izquierda es su reflejo.
var wing_tip: Vector3 = Vector3.ZERO


func propeller() -> MeshInstance3D:
	return _instance(&"Propeller", _moving_material)
