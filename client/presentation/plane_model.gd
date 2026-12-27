extends "res://presentation/toy_model.gd"
## Avión "plane": fuselaje con alas, hélice y vidrio. Se genera con art/vehicles/build_plane.py.

const SCENE: PackedScene = preload("res://assets/vehicles/plane/plane.glb")
const ALBEDO: Texture2D = preload("res://assets/vehicles/plane/plane_albedo.png")
const ORM: Texture2D = preload("res://assets/vehicles/plane/plane_orm.png")
const NORMAL: Texture2D = preload("res://assets/vehicles/plane/plane_normal.png")
const MASK: Texture2D = preload("res://assets/vehicles/plane/plane_mask.png")

## Eje de la hélice respecto del centro del vehículo.
const HUB: Vector3 = Vector3(0.0, -0.03, -1.44)
## Encastre del soporte de exhibición, en la panza.
const SOCKET: Vector3 = Vector3(0.0, -0.36, 0.0)


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, SCENE, ALBEDO, ORM, NORMAL, MASK)


func propeller() -> MeshInstance3D:
	return _instance(&"Propeller", _material)
