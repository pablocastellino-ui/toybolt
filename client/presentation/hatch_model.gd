extends RefCounted
## Auto "hatch": carrocería y ruedas comparten un material con máscara de color; el vidrio
## usa otro, transparente. Se genera con art/vehicles/build_hatch.py.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const SCENE: PackedScene = preload("res://assets/vehicles/hatch/hatch.glb")
const SHADER: Shader = preload("res://presentation/toy_vehicle.gdshader")
const GLASS_SHADER: Shader = preload("res://presentation/toy_glass.gdshader")
const ALBEDO: Texture2D = preload("res://assets/vehicles/hatch/hatch_albedo.png")
const ORM: Texture2D = preload("res://assets/vehicles/hatch/hatch_orm.png")
const NORMAL: Texture2D = preload("res://assets/vehicles/hatch/hatch_normal.png")
const MASK: Texture2D = preload("res://assets/vehicles/hatch/hatch_mask.png")

const WHEEL_RADIUS: float = 0.36
## Centro de cada rueda respecto del centro del vehículo, en valor absoluto.
const WHEEL_OFFSET: Vector2 = Vector2(0.66, 1.0)

var _body: Mesh
var _wheel: Mesh
var _glass: Mesh
var _material: ShaderMaterial
var _glass_material: ShaderMaterial


func _init(paint: ToyPalette.Paint) -> void:
	var source: Node = SCENE.instantiate()
	_body = (source.find_child("Body") as MeshInstance3D).mesh
	_wheel = (source.find_child("Wheel") as MeshInstance3D).mesh
	_glass = (source.find_child("Glass") as MeshInstance3D).mesh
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
	# Pintura con escamas de metal o esmalte liso, según el color.
	var metallic: bool = paint in ToyPalette.METAL_PAINTS
	_material.set_shader_parameter(&"flake", 1.0 if metallic else 0.0)
	_material.set_shader_parameter(&"clearcoat", 1.0 if metallic else 0.7)
	_glass_material = ShaderMaterial.new()
	_glass_material.shader = GLASS_SHADER
	_glass_material.set_shader_parameter(&"orm_map", ORM)


func body() -> MeshInstance3D:
	return _instance(_body, _material)


func glass() -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(_glass, _glass_material)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(_wheel, _material)
	if left:
		instance.rotation.y = PI
	return instance


func _instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance
