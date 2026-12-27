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

## Golpes en el borde de fuga y el estabilizador: el primero de cada avión sale de aquí.
const REAR_DENTS: Array[Array] = [
	[Vector3(1.05, 0.5, 0.45), Vector3(0.0, -0.6, -1.0), 0.6],
	[Vector3(-1.05, 0.5, 0.45), Vector3(0.0, -0.6, -1.0), 0.6],
	[Vector3(0.45, 0.83, 1.7), Vector3(0.0, -0.8, -0.6), 0.45],
]
## Resto de los golpes: bordes de ala, puntas, capó y fuselaje.
const DENTS: Array[Array] = [
	[Vector3(1.45, 0.48, -0.25), Vector3(0.0, -0.3, 1.0), 0.62],
	[Vector3(-1.45, 0.48, -0.25), Vector3(0.0, -0.3, 1.0), 0.62],
	[Vector3(1.9, 0.5, 0.15), Vector3(-0.2, -1.0, 0.0), 0.6],
	[Vector3(-1.9, 0.5, 0.15), Vector3(0.2, -1.0, 0.0), 0.6],
	[Vector3(0.3, 0.0, -1.2), Vector3(-1.0, 0.0, 0.0), 0.42],
	[Vector3(-0.1, 0.15, -1.1), Vector3(0.0, -1.0, 0.0), 0.42],
	[Vector3(0.3, -0.05, 0.75), Vector3(-1.0, 0.0, 0.0), 0.4],
]
const GLASS_HITS: Array[Array] = [
	[Vector3(0.1, 0.3, -0.58), Vector3(0.0, -1.0, 0.6), 0.28],
	[Vector3(0.32, 0.2, 0.0), Vector3(-1.0, 0.0, 0.0), 0.28],
	[Vector3(-0.32, 0.2, 0.25), Vector3(1.0, 0.0, 0.0), 0.28],
]
const SOOT: Vector4 = Vector4(0.12, 0.05, -1.2, 0.8)
## Desde donde sale el humo.
const ENGINE: Vector3 = Vector3(0.0, 0.12, -1.15)


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, SCENE, ALBEDO, ORM, NORMAL, MASK)


func propeller() -> MeshInstance3D:
	return _instance(&"Propeller", _moving_material)
