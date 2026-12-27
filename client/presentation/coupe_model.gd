extends RefCounted
## Auto "coupe": carrocería y rueda comparten un material con máscara de color.
## Se genera con art/vehicles/build_coupe.py.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const SCENE: PackedScene = preload("res://assets/vehicles/coupe/coupe.glb")
const SHADER: Shader = preload("res://presentation/toy_vehicle.gdshader")
const ALBEDO: Texture2D = preload("res://assets/vehicles/coupe/coupe_albedo.png")
const ORM: Texture2D = preload("res://assets/vehicles/coupe/coupe_orm.png")
const NORMAL: Texture2D = preload("res://assets/vehicles/coupe/coupe_normal.png")
const MASK: Texture2D = preload("res://assets/vehicles/coupe/coupe_mask.png")

var _body: Mesh
var _wheel: Mesh
var _material: ShaderMaterial


func _init(paint: ToyPalette.Paint) -> void:
	var source: Node = SCENE.instantiate()
	_body = (source.find_child("Body") as MeshInstance3D).mesh
	_wheel = (source.find_child("Wheel") as MeshInstance3D).mesh
	source.free()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"albedo_map", ALBEDO)
	_material.set_shader_parameter(&"orm_map", ORM)
	_material.set_shader_parameter(&"normal_map", NORMAL)
	_material.set_shader_parameter(&"mask_map", MASK)
	_material.set_shader_parameter(&"paint_color", ToyPalette.COLORS[paint])
	# Franjas crema, salvo donde no se distinguirían de la carrocería.
	var light: bool = paint in [ToyPalette.Paint.WHITE, ToyPalette.Paint.YELLOW]
	_material.set_shader_parameter(&"stripe_color",
			ToyPalette.INK if light else ToyPalette.CREAM)
	_material.set_shader_parameter(&"clearcoat",
			0.8 if paint in ToyPalette.METAL_PAINTS else 0.3)


func body() -> MeshInstance3D:
	return _instance(_body)


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(_wheel)
	if left:
		instance.rotation.y = PI
	return instance


func _instance(mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material
	return instance
