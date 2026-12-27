extends "res://presentation/toy_model.gd"
## Auto: carrocería, vidrio y una rueda que sirve para las cuatro.

var wheel_radius: float = 0.36
## Centro de cada rueda respecto del centro del vehículo, en valor absoluto.
var wheel_offset: Vector2 = Vector2(0.66, 1.0)


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Wheel", _moving_material)
	if left:
		instance.rotation.y = PI
	return instance
