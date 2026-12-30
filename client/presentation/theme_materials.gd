extends RefCounted
## Materiales por familia de los escenarios temáticos (docs/flujo-escenarios.md). Cada malla
## de un .glb de escenario nombra sus materiales con una familia, trae el color por vértice en
## lineal y las UV en unidades. Los usan tools/bake_theme.gd y, en carrera, los sueltos.

const KITCHEN: String = "res://assets/kitchen/textures/"
const SHARED: String = "res://assets/tracks/textures/"

## folder y texture: de dónde salen los mapas (sin texture, material liso). units: unidades que
## cubre. mean: media lineal del albedo neutro, para compensarla.
const FAMILIES: Dictionary[String, Dictionary] = {
	"wood": {"folder": KITCHEN, "texture": "wood", "units": 24.0, "mean": 0.695,
			"roughness": 0.45, "clearcoat": 0.2, "clearcoat_roughness": 0.5},
	"steel": {"folder": KITCHEN, "texture": "steel", "units": 16.0, "mean": 0.694,
			"roughness": 0.35, "metallic": 1.0},
	"ceramic": {"folder": KITCHEN, "texture": "ceramic", "units": 24.0, "mean": 0.89,
			"roughness": 0.2, "clearcoat": 0.3},
	"cloth": {"folder": KITCHEN, "texture": "cloth", "units": 8.0, "mean": 0.693,
			"roughness": 0.95},
	"painted": {"folder": KITCHEN, "texture": "painted", "units": 24.0, "mean": 0.848,
			"roughness": 0.6},
	"plastic": {"folder": KITCHEN, "texture": "plastic", "units": 16.0, "mean": 0.702,
			"roughness": 0.35, "clearcoat": 0.25},
	"stone": {"folder": KITCHEN, "texture": "stone", "units": 24.0, "mean": 0.64,
			"roughness": 0.55},
	"paper": {"folder": KITCHEN, "texture": "paper", "units": 16.0, "mean": 0.729,
			"roughness": 0.9},
	"plaster": {"folder": KITCHEN, "texture": "plaster", "units": 32.0, "mean": 0.845,
			"roughness": 0.95},
	"grass": {"folder": SHARED, "texture": "grass", "units": 40.0, "mean": 0.36,
			"roughness": 0.95},
	"soil": {"folder": SHARED, "texture": "soil", "units": 30.0, "mean": 0.678,
			"roughness": 0.96},
	"tiles": {"folder": SHARED, "texture": "tiles", "units": 32.0, "mean": 0.725,
			"roughness": 0.7},
	"concrete": {"folder": SHARED, "texture": "concrete", "units": 32.0, "mean": 0.727,
			"roughness": 0.85},
	"brick": {"folder": SHARED, "texture": "brick", "units": 32.0, "mean": 0.702,
			"roughness": 0.9},
	"cobble": {"folder": SHARED, "texture": "cobble", "units": 24.0, "mean": 0.634,
			"roughness": 0.8},
	"asphalt": {"folder": SHARED, "texture": "asphalt", "units": 32.0, "mean": 0.675,
			"roughness": 0.9},
	"bark": {"folder": SHARED, "texture": "bark", "units": 20.0, "mean": 0.666,
			"roughness": 0.95},
	"planks": {"folder": SHARED, "texture": "planks", "units": 32.0, "mean": 0.713,
			"roughness": 0.6},
	"vinyl": {"folder": SHARED, "texture": "vinyl", "units": 48.0, "mean": 0.756,
			"roughness": 0.35, "clearcoat": 0.2, "clearcoat_roughness": 0.5},
	"carpet": {"folder": SHARED, "texture": "carpet", "units": 12.0, "mean": 0.677,
			"roughness": 0.98},
	"sand": {"folder": SHARED, "texture": "sand", "units": 24.0, "mean": 0.75,
			"roughness": 0.95},
	"hay": {"folder": SHARED, "texture": "hay", "units": 20.0, "mean": 0.653,
			"roughness": 0.9},
	"leaf": {"units": 16.0, "roughness": 0.65},
	# Lo que emite luz (tubos, pantallas, brasas): el color del vértice sin iluminar.
	"glow": {"units": 16.0, "roughness": 0.5, "energy": 1.25},
	# Con sombreador propio; foliage usa las UV del atlas tal cual.
	"foliage": {"units": 1.0, "shader": "res://presentation/foliage.gdshader", "mean": 0.45},
	"water": {"units": 16.0, "shader": "res://presentation/water_surface.gdshader"},
	"puddle": {"units": 16.0, "shader": "res://presentation/puddle.gdshader"},
	"glass": {"units": 16.0, "roughness": 0.08, "metallic": 0.3},
}

var _materials: Dictionary[String, Material] = {}


## Mallas de un .glb, por nombre de nodo.
func load_meshes(path: String) -> Dictionary:
	var result: Dictionary = {}
	var scene: Node = (load(path) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		result[String(node.name)] = (node as MeshInstance3D).mesh
	scene.free()
	return result


## Copia con las UV, colores, tangentes y materiales que esperan las familias.
func convert(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface: int in source.get_surface_count():
		var family: String = source.surface_get_material(surface).resource_name
		if not FAMILIES.has(family):
			push_error("Familia desconocida: %s" % family)
			family = "painted"
		var arrays: Array = source.surface_get_arrays(surface)
		var uvs := PackedVector2Array()
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			uvs.append(uv / float(FAMILIES[family]["units"]))
		var colors := PackedColorArray()
		for color: Color in arrays[Mesh.ARRAY_COLOR]:
			colors.append(color.linear_to_srgb())
		add_surface(mesh, family, arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], uvs,
				colors, arrays[Mesh.ARRAY_INDEX])
	return mesh


## Superficie de una familia, con UV ya en vueltas de textura y colores en sRGB.
func add_surface(mesh: ArrayMesh, family: String, vertices: PackedVector3Array,
		normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tool := SurfaceTool.new()
	tool.create_from(raw, 0)
	tool.generate_tangents()
	# Atributos comprimidos: la pista entra en el límite de tamaño. No en el follaje, que trae
	# normales que no son perpendiculares a las tarjetas.
	tool.commit(mesh, 0 if family == "foliage" else Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material(family))


func material(family: String) -> Material:
	if _materials.has(family):
		return _materials[family]
	var data: Dictionary = FAMILIES[family]
	if data.has("shader"):
		var custom := ShaderMaterial.new()
		custom.resource_name = family
		custom.shader = load(data["shader"])
		if family == "foliage":
			custom.set_shader_parameter(&"leaves", load(SHARED + "leaves_albedo.png"))
			custom.set_shader_parameter(&"gain", 1.0 / float(data["mean"]))
		elif family == "puddle":
			# Debajo de la guía (-10): así el charco no la tapa (RF-85).
			custom.render_priority = -11
		_materials[family] = custom
		return custom
	var result := StandardMaterial3D.new()
	result.resource_name = family
	result.vertex_color_use_as_albedo = true
	result.vertex_color_is_srgb = true
	result.roughness = data["roughness"]
	result.metallic = data.get("metallic", 0.0)
	if data.has("energy"):
		var energy: float = data["energy"]
		result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		result.albedo_color = Color(energy, energy, energy)
	var clearcoat: float = data.get("clearcoat", 0.0)
	result.clearcoat_enabled = clearcoat > 0.0
	result.clearcoat = clearcoat
	# En la madera y el vinilo, un barniz liso deja una mancha blanca donde refleja el sol.
	result.clearcoat_roughness = data.get("clearcoat_roughness", 0.2)
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Hojas y láminas se ven de ambos lados.
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	if data.has("texture"):
		var path: String = "%s%s_%%s.png" % [data["folder"], data["texture"]]
		result.albedo_texture = load(path % "albedo")
		var gain: float = 1.0 / maxf(data["mean"], 0.35)
		result.albedo_color = Color(gain, gain, gain).linear_to_srgb()
		var orm: Texture2D = load(path % "orm")
		result.ao_enabled = true
		result.ao_texture = orm
		result.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		result.roughness = 1.0
		result.roughness_texture = orm
		result.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if data.get("metallic", 0.0) > 0.0:
			result.metallic_texture = orm
			result.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		result.normal_enabled = true
		result.normal_texture = load(path % "normal")
	_materials[family] = result
	return result
