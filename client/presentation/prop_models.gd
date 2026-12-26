extends RefCounted
## Modelos de primitivas para cápsulas, misiles y pegamento.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")

const REPAIR_COLOR: Color = Color("#54BAA6")
const TRAP_COLOR: Color = Color("#571F69")
const CORK: Color = Color("#C89B62")

var _materials: Dictionary[Color, StandardMaterial3D] = {}


## Transparente con borde crema; la de reparación lleva su color y su cruz.
func capsule(repair: bool) -> Node3D:
	var root := Node3D.new()
	var tint: Color = REPAIR_COLOR if repair else Color(0.85, 0.93, 1.0)
	tint.a = 0.3
	var shell := SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	_add(root, shell, _material(tint))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.94
	rim.outer_radius = 1.16
	rim.rings = 24
	rim.ring_segments = 6
	_add(root, rim, _material(ToyPalette.CREAM)).rotation.x = PI / 2.0
	if repair:
		for size: Vector3 in [Vector3(1.2, 0.36, 0.36), Vector3(0.36, 1.2, 0.36)]:
			var bar := BoxMesh.new()
			bar.size = size
			_add(root, bar, _material(REPAIR_COLOR))
	return root


func missile() -> Node3D:
	var root := Node3D.new()
	_cylinder(root, 0.45, 0.55, 1.4, Vector3.ZERO, _material(CORK))
	_cylinder(root, 0.58, 0.58, 0.3, Vector3(0, 0, 0.35), _material(Color("#DA2A11")))
	return root


func puff(radius: float) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var instance := MeshInstance3D.new()
	instance.mesh = sphere
	instance.material_override = _material(Color(0.96, 0.94, 0.88, 0.5))
	return instance


## Mancha en el suelo, o nube de gotas si quedó en el aire.
func glue(cloud: bool) -> Node3D:
	var root := Node3D.new()
	root.set_meta(&"cloud", cloud)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var color: Color = TRAP_COLOR.lightened(0.1)
	color.a = 0.6 if cloud else 0.92
	for index: int in 9:
		var radius: float = random.randf_range(0.6, 1.2)
		var at := Vector3.ZERO if index == 0 \
				else Vector3(random.randf_range(-1.7, 1.7), 0.0, random.randf_range(-1.7, 1.7))
		if cloud:
			at.y = random.randf_range(-0.7, 0.7)
			var drop := SphereMesh.new()
			drop.radius = radius * 0.7
			drop.height = radius * 1.4
			_add(root, drop, _material(color)).position = at
		else:
			var disc := CylinderMesh.new()
			disc.top_radius = radius
			disc.bottom_radius = radius * 1.1
			disc.height = 0.12 + index * 0.005
			_add(root, disc, _material(color)).position = at
	return root


func _cylinder(root: Node3D, top: float, bottom: float, length: float, at: Vector3,
		material: StandardMaterial3D) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = length
	var instance: MeshInstance3D = _add(root, mesh, material)
	instance.rotation.x = -PI / 2.0
	instance.position = at


func _add(root: Node3D, mesh: PrimitiveMesh, material: StandardMaterial3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return instance


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material: StandardMaterial3D = ToyPalette.plastic(color)
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[color] = material
	return _materials[color]
