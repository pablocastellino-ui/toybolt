extends RefCounted
## Materiales y piezas comunes de los modelos de metal a escala (art/vehicles/toy_kit.py).
## Cada modelo tiene una carrocería, una pieza móvil y un vidrio que comparten sus texturas.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const SHADER: Shader = preload("res://presentation/toy_vehicle.gdshader")
const GLASS_SHADER: Shader = preload("res://presentation/toy_glass.gdshader")

var _meshes: Dictionary[StringName, Mesh] = {}
var _material: ShaderMaterial
var _glass_material: ShaderMaterial


func _setup(paint: ToyPalette.Paint, scene: PackedScene, albedo: Texture2D, orm: Texture2D,
		normal: Texture2D, mask: Texture2D) -> void:
	var source: Node = scene.instantiate()
	for node: Node in source.find_children("*", "MeshInstance3D", true, false):
		_meshes[node.name] = (node as MeshInstance3D).mesh
	source.free()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"albedo_map", albedo)
	_material.set_shader_parameter(&"orm_map", orm)
	_material.set_shader_parameter(&"normal_map", normal)
	_material.set_shader_parameter(&"mask_map", mask)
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
	_glass_material.set_shader_parameter(&"orm_map", orm)


func body() -> MeshInstance3D:
	return _instance(&"Body", _material)


func glass() -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Glass", _glass_material)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _instance(part: StringName, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _meshes[part]
	instance.material_override = material
	return instance
