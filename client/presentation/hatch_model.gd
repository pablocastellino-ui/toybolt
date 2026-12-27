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

## Golpes en las esquinas traseras: el primero de cada vehículo sale de aquí.
const REAR_DENTS: Array[Array] = [
	[Vector3(0.62, -0.42, 1.72), Vector3(-0.35, 0.0, -1.0), 0.55],
	[Vector3(-0.62, -0.42, 1.72), Vector3(0.35, 0.0, -1.0), 0.55],
]
## Resto de los golpes: paragolpes, laterales, capó y techo. El portón queda entero para que el
## color se siga reconociendo (RF-81).
const DENTS: Array[Array] = [
	[Vector3(0.7, -0.55, -1.62), Vector3(-0.7, 0.0, 0.7), 0.5],
	[Vector3(-0.7, -0.55, -1.62), Vector3(0.7, 0.0, 0.7), 0.5],
	[Vector3(0.82, -0.4, -0.1), Vector3(-1.0, 0.0, 0.0), 0.52],
	[Vector3(-0.82, -0.4, 0.15), Vector3(1.0, 0.0, 0.0), 0.52],
	[Vector3(0.3, -0.2, -1.15), Vector3(0.0, -1.0, 0.15), 0.48],
	[Vector3(-0.42, 0.25, 0.85), Vector3(0.25, -1.0, 0.0), 0.45],
	[Vector3(0.55, 0.2, 0.25), Vector3(-0.45, -1.0, 0.0), 0.4],
]
const GLASS_HITS: Array[Array] = [
	[Vector3(0.28, 0.02, -0.45), Vector3(0.0, -1.0, 0.7), 0.36],
	[Vector3(-0.22, 0.02, 1.42), Vector3(0.0, -0.6, -1.0), 0.34],
	[Vector3(0.7, 0.05, 0.05), Vector3(-1.0, -0.2, 0.0), 0.3],
]
## Hollín: centro, junto a las rejillas del capó, y alcance.
const SOOT: Vector4 = Vector4(0.2, -0.18, -0.95, 0.75)
## Desde donde sale el humo.
const ENGINE: Vector3 = Vector3(0.0, -0.15, -1.25)


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, SCENE, ALBEDO, ORM, NORMAL, MASK)


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Wheel", _moving_material)
	if left:
		instance.rotation.y = PI
	return instance
