extends RefCounted
## Materiales y piezas comunes de los modelos de metal a escala (art/vehicles/toy_kit.py).
## Cada modelo tiene una carrocería, una pieza móvil y un vidrio que comparten sus texturas.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const SHADER: Shader = preload("res://presentation/toy_vehicle.gdshader")
const GLASS_SHADER: Shader = preload("res://presentation/toy_glass.gdshader")
const LAMP_SHADER: Shader = preload("res://presentation/toy_lamp.gdshader")
## Nombre del material de Blender de la superficie de faros y balizas.
const LAMP_SURFACE: String = "Lamp"

const MAX_DENTS: int = 8
## Lado del volumen de ruido del daño.
const NOISE_SIDE: int = 64

## Compartido por todos los vehículos: se crea con el primero.
static var _noise: ImageTexture3D

var _meshes: Dictionary[StringName, Mesh] = {}
var _material: ShaderMaterial
var _glass_material: ShaderMaterial
var _lamp_material: ShaderMaterial
## Las piezas que giran usan las mismas texturas, pero no se deforman.
var _moving_material: ShaderMaterial
var _dent_points: PackedVector3Array = PackedVector3Array()

## Golpes posibles (RF-82), como [punto aproximado, dirección hacia adentro, radio]. Uno de los
## traseros va siempre primero: es lo que se ve desde la cámara de carrera.
var rear_dents: Array[Array] = []
var dents: Array[Array] = []
var glass_hits: Array[Array] = []
## Hollín: centro y alcance.
var soot: Vector4 = Vector4.ZERO
## Desde donde sale el humo.
var engine: Vector3 = Vector3.ZERO
## Apoyo de la pila turbo.
var turbo_mount: Vector3 = Vector3.ZERO


## Los archivos de cada modelo se llaman como su carpeta.
func _setup(paint: ToyPalette.Paint, name: String) -> void:
	var base: String = "res://assets/vehicles/%s/%s" % [name, name]
	var scene := load(base + ".glb") as PackedScene
	var source: Node = scene.instantiate()
	for node: Node in source.find_children("*", "MeshInstance3D", true, false):
		_meshes[node.name] = (node as MeshInstance3D).mesh
	source.free()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"albedo_map", load(base + "_albedo.png"))
	_material.set_shader_parameter(&"orm_map", load(base + "_orm.png"))
	_material.set_shader_parameter(&"normal_map", load(base + "_normal.png"))
	_material.set_shader_parameter(&"mask_map", load(base + "_mask.png"))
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
	_glass_material.set_shader_parameter(&"orm_map", load(base + "_orm.png"))
	_lamp_material = ShaderMaterial.new()
	_lamp_material.shader = LAMP_SHADER
	for map: String in ["albedo", "orm", "normal"]:
		_lamp_material.set_shader_parameter(map + "_map", load(base + "_%s.png" % map))
	for material: ShaderMaterial in [_material, _glass_material, _lamp_material]:
		material.set_shader_parameter(&"noise_volume", _noise_volume())
	_moving_material = _material.duplicate() as ShaderMaterial


## La carrocería lleva un material por superficie: las luces, si las hay, tienen el suyo.
func body() -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh: Mesh = _meshes[&"Body"]
	instance.mesh = mesh
	for surface: int in mesh.get_surface_count():
		var source: Material = mesh.surface_get_material(surface)
		var lamp: bool = source != null and source.resource_name == LAMP_SURFACE
		instance.set_surface_override_material(surface, _lamp_material if lamp else _material)
	return instance


func glass() -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Glass", _glass_material)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _instance(part: StringName, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _meshes[part]
	instance.material_override = material
	return instance


## Reparte los golpes de este vehículo: la semilla decide cuáles aparecen primero.
func setup_damage(seed_id: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_id * 7919 + 17
	var first_rear: int = random.randi_range(0, rear_dents.size() - 1)
	var order: Array[Array] = dents.duplicate()
	for index: int in rear_dents.size():
		if index != first_rear:
			order.append(rear_dents[index])
	for index: int in range(order.size() - 1, 0, -1):
		var other: int = random.randi_range(0, index)
		var held: Array = order[index]
		order[index] = order[other]
		order[other] = held
	order.push_front(rear_dents[first_rear])
	var centers := PackedVector4Array()
	var directions := PackedVector4Array()
	var body_surface: TriangleMesh = _meshes[&"Body"].generate_triangle_mesh()
	for index: int in mini(order.size(), MAX_DENTS):
		var inward: Vector3 = (order[index][1] as Vector3).normalized()
		var point: Vector3 = _on_surface(body_surface, order[index][0], inward)
		var radius: float = (order[index][2] as float) * random.randf_range(0.9, 1.1)
		_dent_points.append(point)
		centers.append(Vector4(point.x, point.y, point.z, radius))
		# Los primeros aparecen con poco daño; los últimos, casi destruido.
		directions.append(Vector4(inward.x, inward.y, inward.z, 0.1 + index * 0.085))
	var cracks := PackedVector4Array()
	var glass_surface: TriangleMesh = _meshes[&"Glass"].generate_triangle_mesh()
	var first: int = random.randi_range(0, glass_hits.size() - 1)
	for index: int in 2:
		var hit: Array = glass_hits[(first + index) % glass_hits.size()]
		var point: Vector3 = _on_surface(glass_surface, hit[0], (hit[1] as Vector3).normalized())
		cracks.append(Vector4(point.x, point.y, point.z, hit[2] as float))
	# La carrocería y el vidrio comparten la semilla: se hunden igual.
	var noise_seed: float = random.randf() * 40.0
	for material: ShaderMaterial in [_material, _glass_material, _lamp_material]:
		material.set_shader_parameter(&"dent_center", centers)
		material.set_shader_parameter(&"dent_dir", directions)
		material.set_shader_parameter(&"dent_count", centers.size())
		material.set_shader_parameter(&"seed", noise_seed)
	_material.set_shader_parameter(&"soot_spot", soot)
	_glass_material.set_shader_parameter(&"crack_spot", cracks)
	_glass_material.set_shader_parameter(&"crack_count", cracks.size())


## Daño visible, de 0 (intacto) a 1.
func set_damage(value: float) -> void:
	_material.set_shader_parameter(&"damage", value)
	_glass_material.set_shader_parameter(&"damage", value)
	_lamp_material.set_shader_parameter(&"damage", value)


## Lugares golpeados, respecto del centro del vehículo.
func dent_points() -> PackedVector3Array:
	return _dent_points


static func _noise_volume() -> ImageTexture3D:
	if _noise == null:
		var random := RandomNumberGenerator.new()
		random.seed = 1
		var layers: Array[Image] = []
		for layer: int in NOISE_SIDE:
			var bytes := PackedByteArray()
			bytes.resize(NOISE_SIDE * NOISE_SIDE)
			for index: int in bytes.size():
				bytes[index] = random.randi() & 255
			layers.append(Image.create_from_data(NOISE_SIDE, NOISE_SIDE, false, Image.FORMAT_L8,
					bytes))
		_noise = ImageTexture3D.new()
		_noise.create(Image.FORMAT_L8, NOISE_SIDE, NOISE_SIDE, NOISE_SIDE, false, layers)
	return _noise


static func _on_surface(surface: TriangleMesh, near: Vector3, inward: Vector3) -> Vector3:
	var hit: Dictionary = surface.intersect_ray(near - inward * 3.0, inward)
	return hit["position"] if not hit.is_empty() else near
