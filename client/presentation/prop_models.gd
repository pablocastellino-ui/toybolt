extends RefCounted
## Modelos de las cápsulas y las armas (art/powerups/build_powerups.py) y las mallas simples que
## los acompañan.

const MODELS: PackedScene = preload("res://assets/powerups/powerups.glb")
const CAPSULE_SHADER: Shader = preload("res://presentation/toy_capsule.gdshader")

## Inclinación de la cápsula, para que se lean las dos mitades mientras gira.
const CAPSULE_TILT: float = deg_to_rad(20.0)
const TRACER_COLOR: Color = Color(5.0, 2.4, 0.35)
const FLAME_COLOR: Color = Color(4.5, 1.9, 0.3)
const PUFF_COLOR: Color = Color(0.62, 0.61, 0.6, 0.7)
## Materiales del archivo de Blender cuya luz varía en carrera.
const MINE_LIGHT: StringName = &"MineLight"
const EMP_GLOW: StringName = &"EmpGlow"

var _meshes: Dictionary[StringName, Mesh] = {}
var _puff_material: StandardMaterial3D
var _tracer_mesh: SphereMesh
var _flame_mesh: CylinderMesh
var _scorch_mesh: PlaneMesh
var _marker_mesh: PlaneMesh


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
				if material.resource_name == "Shell":
					mesh.surface_set_material(index, shell)
		result[node.name] = mesh
	scene.free()
	return result


## El material de ese nombre en una malla, o null.
func material_of(part: StringName, material_name: StringName) -> StandardMaterial3D:
	var mesh: Mesh = _meshes[part]
	for index: int in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(index)
		if material is StandardMaterial3D and material.resource_name == material_name:
			return material as StandardMaterial3D
	return null


## Mitad de arriba transparente; la de reparación lleva su color y su cruz.
func capsule(repair: bool) -> Node3D:
	var root := Node3D.new()
	var model: MeshInstance3D = _add(root, &"CapsuleRepair" if repair else &"Capsule")
	model.rotation.x = CAPSULE_TILT
	return root


## Misil con su llama corta en la cola. La estela la pone quien lo dibuja.
func guided_missile() -> Node3D:
	var root := Node3D.new()
	_add(root, &"GuidedMissile").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var fire: MeshInstance3D = flame(0.14, 0.9)
	fire.rotation.x = PI * 0.5
	fire.position.z = 1.4
	root.add_child(fire)
	return root


## Obús con un trazo breve detrás.
func cannon_shell() -> Node3D:
	var root := Node3D.new()
	_add(root, &"CannonShell").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var streak: MeshInstance3D = flame(0.12, 2.2)
	streak.rotation.x = PI * 0.5
	streak.position.z = 1.5
	root.add_child(streak)
	return root


func bomb() -> Node3D:
	var root := Node3D.new()
	_add(root, &"Bomb").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


## Apoya sobre su origen.
func mine() -> Node3D:
	var root := Node3D.new()
	_add(root, &"Mine").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


## Cuelga de su origen.
func jump_jet() -> Node3D:
	var root := Node3D.new()
	_add(root, &"JumpJet")
	return root


func emp_coil() -> Node3D:
	var root := Node3D.new()
	_add(root, &"EmpCoil")
	return root


## Placa de blindaje, centrada, con el grosor en Z.
func armor_plate() -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _meshes[&"ArmorPlate"]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Cono de llama que sale hacia +Y desde su centro: la base ancha queda abajo.
func flame(radius: float, length: float) -> MeshInstance3D:
	if _flame_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = FLAME_COLOR
		_flame_mesh = CylinderMesh.new()
		_flame_mesh.top_radius = 0.0
		_flame_mesh.bottom_radius = 1.0
		_flame_mesh.height = 1.0
		_flame_mesh.radial_segments = 10
		_flame_mesh.rings = 0
		_flame_mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = _flame_mesh
	instance.scale = Vector3(radius, length, radius)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Bocanada de la estela del misil: siempre mira a la cámara y se funde en los bordes.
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
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _radial([0.0, 0.45, 1.0],
			[Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	return material


## Mancha quemada bajo el napalm, de `radius` unidades.
func scorch(radius: float) -> MeshInstance3D:
	if _scorch_mesh == null:
		_scorch_mesh = _floor_quad([0.0, 0.55, 0.8, 1.0], [Color(0.01, 0.008, 0.006, 0.95),
				Color(0.05, 0.028, 0.015, 0.85), Color(0.08, 0.045, 0.02, 0.45),
				Color(0.08, 0.045, 0.02, 0.0)])
	return _flat(_scorch_mesh, radius)


## Aviso en el suelo donde va a caer una bomba: un círculo rojo (RF-81).
func bomb_marker(radius: float) -> MeshInstance3D:
	if _marker_mesh == null:
		_marker_mesh = _floor_quad([0.0, 0.66, 0.74, 0.92, 1.0], [Color(1, 0.05, 0.02, 0.18),
				Color(1, 0.05, 0.02, 0.22), Color(1, 0.1, 0.03, 0.95), Color(1, 0.1, 0.03, 0.9),
				Color(1, 0.1, 0.03, 0.0)])
	return _flat(_marker_mesh, radius)


## Trazadora de la ametralladora: estirada hacia atrás, para seguirla con la vista.
func tracer() -> Node3D:
	if _tracer_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = TRACER_COLOR
		_tracer_mesh = SphereMesh.new()
		_tracer_mesh.radius = 0.11
		_tracer_mesh.height = 0.22
		_tracer_mesh.radial_segments = 8
		_tracer_mesh.rings = 4
		_tracer_mesh.material = material
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _tracer_mesh
	body.scale.z = 14.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	return root


static func _radial(offsets: Array, colors: Array) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


# Plano horizontal de lado 2 con un degradado radial, sin luz.
static func _floor_quad(offsets: Array, colors: Array) -> PlaneMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = _radial(offsets, colors)
	material.render_priority = -1
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0
	plane.material = material
	return plane


static func _flat(mesh: Mesh, radius: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.scale = Vector3(radius, 1.0, radius)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _add(root: Node3D, part: StringName) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _meshes[part]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return instance
