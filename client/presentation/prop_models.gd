extends RefCounted
## Modelos de juguete de cápsulas y powerups (art/powerups/build_powerups.py).

const MODELS: PackedScene = preload("res://assets/powerups/powerups.glb")
const CAPSULE_SHADER: Shader = preload("res://presentation/toy_capsule.gdshader")

## Inclinación de la cápsula, para que se lean las dos mitades mientras gira.
const CAPSULE_TILT: float = deg_to_rad(20.0)
## El charco se modela sobre su base; así queda apenas encima del suelo.
const STAIN_DROP: float = 0.07
const SHOT_COLOR: Color = Color("#FFD23F")
const PUFF_COLOR: Color = Color(0.96, 0.94, 0.88, 0.75)
const MARBLE_RADIUS: float = 0.45
const MARBLE_PARTS: Array[StringName] = [&"Marble", &"Marble1", &"Marble2"]

var _meshes: Dictionary[StringName, Mesh] = {}
var _puff_material: StandardMaterial3D
var _shot_mesh: SphereMesh


func _init() -> void:
	_meshes = load_meshes()


## Mallas del archivo de Blender, por nombre. Quedan compartidas, con sus materiales.
static func load_meshes() -> Dictionary[StringName, Mesh]:
	var result: Dictionary[StringName, Mesh] = {}
	var shell := ShaderMaterial.new()
	shell.shader = CAPSULE_SHADER
	var scene: Node = MODELS.instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for index: int in mesh.get_surface_count():
			var material: Material = mesh.surface_get_material(index)
			if material is StandardMaterial3D:
				# El importador no siempre lo activa, y sin esto el modelo sale blanco.
				(material as StandardMaterial3D).vertex_color_use_as_albedo = true
				if material.resource_name == "GlueDrop":
					# Las gotas se enciman: así no se ven las caras de adentro.
					(material as StandardMaterial3D).depth_draw_mode = \
							BaseMaterial3D.DEPTH_DRAW_ALWAYS
				if material.resource_name == "Shell":
					mesh.surface_set_material(index, shell)
		result[node.name] = mesh
	scene.free()
	return result


## Mitad de arriba transparente; la de reparación lleva su color y su cruz.
func capsule(repair: bool) -> Node3D:
	var root := Node3D.new()
	var model: MeshInstance3D = _add(root, &"CapsuleRepair" if repair else &"Capsule")
	model.rotation.x = CAPSULE_TILT
	return root


func missile() -> Node3D:
	var root := Node3D.new()
	_add(root, &"Missile").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


func rubber_band() -> Node3D:
	var root := Node3D.new()
	_add(root, &"RubberBand").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


## La sombra apoya la canica en el suelo.
func marble(variant: int = 0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = marble_mesh(variant)
	return instance


func marble_mesh(variant: int) -> Mesh:
	return _meshes[MARBLE_PARTS[variant % MARBLE_PARTS.size()]]


## El origen está en la base: se estira con la escala en Y.
func spring() -> Node3D:
	var root := Node3D.new()
	_add(root, &"Spring")
	return root


func kitchen_timer() -> Node3D:
	var root := Node3D.new()
	_add(root, &"KitchenTimer")
	return root


## Bocanada de tiza de la estela: siempre mira a la cámara y se funde en los bordes.
func puff(radius: float) -> MeshInstance3D:
	if _puff_material == null:
		_puff_material = soft_material()
		_puff_material.albedo_color = PUFF_COLOR
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 3.2
	var instance := MeshInstance3D.new()
	instance.mesh = quad
	instance.material_override = _puff_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Billboard redondo y difuso, sin luz, con una textura radial generada.
static func soft_material() -> StandardMaterial3D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = texture
	return material


## Mancha en el suelo.
func glue() -> Node3D:
	var root := Node3D.new()
	_add(root, &"GlueStain").position.y = -STAIN_DROP
	return root


## Bolita de la ráfaga: brillante y estirada hacia atrás, para seguirla con la vista.
func shot() -> Node3D:
	if _shot_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = SHOT_COLOR
		_shot_mesh = SphereMesh.new()
		_shot_mesh.radius = 0.26
		_shot_mesh.height = 0.52
		_shot_mesh.radial_segments = 10
		_shot_mesh.rings = 5
		_shot_mesh.material = material
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _shot_mesh
	body.scale.z = 5.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	return root


func _add(root: Node3D, part: StringName) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _meshes[part]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return instance
