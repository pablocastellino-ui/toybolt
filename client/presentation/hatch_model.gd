extends "res://presentation/toy_model.gd"
## Auto "hatch": carrocería, rueda y vidrio. Se genera con art/vehicles/build_hatch.py.

const SCENE: PackedScene = preload("res://assets/vehicles/hatch/hatch.glb")
const ALBEDO: Texture2D = preload("res://assets/vehicles/hatch/hatch_albedo.png")
const ORM: Texture2D = preload("res://assets/vehicles/hatch/hatch_orm.png")
const NORMAL: Texture2D = preload("res://assets/vehicles/hatch/hatch_normal.png")
const MASK: Texture2D = preload("res://assets/vehicles/hatch/hatch_mask.png")

const WHEEL_RADIUS: float = 0.36
## Centro de cada rueda respecto del centro del vehículo, en valor absoluto.
const WHEEL_OFFSET: Vector2 = Vector2(0.66, 1.0)


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, SCENE, ALBEDO, ORM, NORMAL, MASK)


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Wheel", _material)
	if left:
		instance.rotation.y = PI
	return instance
