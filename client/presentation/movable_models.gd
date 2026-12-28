extends RefCounted
## Modelos de los obstáculos sueltos de la Cocina, a 40 u por metro. El origen es el
## centro del cuerpo y el eje de los cilindros es Y. Las medidas las da la simulación.

const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const SEGMENTS: int = 28

## Mallas de los escenarios temáticos (loose_<id> de su .glb), por id de MovableDef.
static var _external: Dictionary[StringName, Mesh] = {}

var _meshes: Dictionary[StringName, Mesh] = {}
var _materials: Dictionary = {}


## size: diámetro, alto y fondo del cuerpo. Una sola malla por tipo, compartida.
func mesh_for(id: StringName, size: Vector3) -> Mesh:
	if _external.has(id):
		return _external[id]
	if not _meshes.has(id):
		_meshes[id] = _build(id, size)
	return _meshes[id]


static func register(id: StringName, mesh: Mesh) -> void:
	_external[id] = mesh


func _build(id: StringName, size: Vector3) -> Mesh:
	var mesh := ArrayMesh.new()
	var r: float = size.x * 0.5
	var h: float = size.y * 0.5
	match id:
		&"cork":
			_lathe(mesh, [Vector2(0, -h), Vector2(r * 0.86, -h), Vector2(r * 0.92, -h * 0.94),
					Vector2(r, h * 0.94), Vector2(r * 0.94, h), Vector2(0, h)],
					_grainy(Color("#B98F62"), 0.95, 0.35, 0.09))
		&"can":
			var steel: Material = _plain(Color("#C4C8CA"), 0.28, 1.0)
			_lathe(mesh, [Vector2(0, -h * 0.95), Vector2(r * 0.88, -h * 0.95),
					Vector2(r * 0.94, -h), Vector2(r, -h * 0.96), Vector2(r, -h * 0.9),
					Vector2(r * 0.97, -h * 0.87)], steel)
			_lathe(mesh, [Vector2(r * 0.97, h * 0.87), Vector2(r, h * 0.9),
					Vector2(r, h * 0.96), Vector2(r * 0.94, h), Vector2(r * 0.88, h * 0.95),
					Vector2(r * 0.6, h * 0.93), Vector2(0, h * 0.93)], steel)
			_band(mesh, r * 0.975, -h * 0.87, h * 0.87,
					_label(Color("#A4552F"), Color("#EFE4CC"), 5))
		&"jar":
			var glass: float = 0.62
			_lathe(mesh, [Vector2(0, -h), Vector2(r * 0.88, -h), Vector2(r, -h * 0.9),
					Vector2(r, h * glass - 0.12), Vector2(r * 0.8, h * glass)],
					_plain(Color("#8A4A22"), 0.12, 0.0))
			_band(mesh, r * 1.01, -h * 0.6, h * 0.25, _label(Color("#E9DEC6"),
					Color("#5B6B4E"), 3))
			_lathe(mesh, [Vector2(r * 0.8, h * glass), Vector2(r * 0.93, h * glass),
					Vector2(r * 0.93, h * 0.97), Vector2(r * 0.86, h), Vector2(0, h)],
					_plain(Color("#2B2C2E"), 0.4, 0.0))
		&"cup":
			var clay: Material = _plain(Color("#5F7F8F"), 0.18, 0.0)
			_lathe(mesh, [Vector2(0, -h * 0.94), Vector2(r * 0.62, -h), Vector2(r * 0.74, -h * 0.94),
					Vector2(r * 0.9, -h * 0.5), Vector2(r * 0.97, h * 0.2), Vector2(r, h * 0.96),
					Vector2(r * 0.96, h), Vector2(r * 0.9, h * 0.96)], clay)
			_lathe(mesh, [Vector2(r * 0.9, h * 0.96), Vector2(r * 0.86, h * 0.2),
					Vector2(r * 0.78, -h * 0.5), Vector2(r * 0.5, -h * 0.84), Vector2(0, -h * 0.86)],
					_plain(Colors.CERAMIC, 0.2, 0.0))
		&"orange":
			var peel: StandardMaterial3D = _grainy(Color("#D9801F"), 0.45, 0.25, 0.35)
			_scatter(peel, 0.3)
			_ball(mesh, r, peel, 0.0)
			_lathe(mesh, [Vector2(0.09 * r, r * 0.985), Vector2(0.07 * r, r * 1.02),
					Vector2(0, r * 1.02)], _plain(Color("#5C6B35"), 0.9, 0.0))
		&"walnut":
			_ball(mesh, r, _grainy(Color("#A3764A"), 0.8, 0.9, 0.12), 0.07)
		&"milk":
			_box(mesh, Vector3(0, -size.y * 0.1, 0), Vector3(size.x, size.y * 0.8, size.z),
					_plain(Color("#EDEBE3"), 0.5, 0.0))
			_box(mesh, Vector3(0, -size.y * 0.22, 0), Vector3(size.x + 0.02, size.y * 0.3,
					size.z + 0.02), _plain(Color("#3F7298"), 0.5, 0.0))
			_gable(mesh, size, _plain(Color("#3F7298"), 0.5, 0.0))
		&"cereal":
			_box(mesh, Vector3.ZERO, size, _plain(Color("#C8963A"), 0.55, 0.0))
			_box(mesh, Vector3(0, size.y * 0.22, 0), Vector3(size.x * 0.84, size.y * 0.24,
					size.z + 0.03), _plain(Color("#F1E8D2"), 0.55, 0.0))
			_disc(mesh, Vector3(0, -size.y * 0.17, 0), size.x * 0.3, size.z + 0.04,
					_plain(Color("#9A3B25"), 0.55, 0.0))
			_disc(mesh, Vector3(0, -size.y * 0.17, 0), size.x * 0.21, size.z + 0.06,
					_plain(Color("#F1E8D2"), 0.55, 0.0))
		&"sugar":
			var cube: StandardMaterial3D = _grainy(Color("#F4F1EA"), 0.7, 0.6, 0.05)
			_scatter(cube, 0.4)
			_box(mesh, Vector3.ZERO, size, cube)
		&"matchbox":
			_box(mesh, Vector3.ZERO, Vector3(size.x, size.y, size.z * 0.99),
					_plain(Color("#8C2F25"), 0.6, 0.0))
			_box(mesh, Vector3.ZERO, Vector3(size.x + 0.02, size.y * 0.8, size.z * 0.9),
					_plain(Color("#D8C39C"), 0.9, 0.0))
			_box(mesh, Vector3.ZERO, Vector3(size.x * 0.62, size.y + 0.02, size.z * 0.55),
					_plain(Color("#EADCBB"), 0.6, 0.0))
		_:
			_box(mesh, Vector3.ZERO, size, _plain(Colors.CARDBOARD, 0.8, 0.0))
	return mesh


func _plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var key: Array = [color, roughness, metallic]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = roughness
		material.metallic = metallic
		_materials[key] = material
	return _materials[key]


# Relieve fino por ruido: cáscara, corcho o azúcar.
static func _grainy(color: Color, roughness: float, depth: float,
		frequency: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	var noise := FastNoiseLite.new()
	noise.frequency = frequency
	var bumps := NoiseTexture2D.new()
	bumps.noise = noise
	bumps.width = 128
	bumps.height = 128
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 6.0
	material.normal_enabled = true
	material.normal_texture = bumps
	material.normal_scale = depth
	material.uv1_scale = Vector3(3.0, 2.0, 1.0)
	return material


# La luz penetra un poco antes de salir. Sin transmitancia: pediría otro pase.
static func _scatter(material: StandardMaterial3D, strength: float) -> void:
	material.subsurf_scatter_enabled = true
	material.subsurf_scatter_strength = strength


# Etiqueta impresa: franja clara al medio y un dibujo simple repetido.
static func _label(base: Color, print_color: Color, repeats: int) -> StandardMaterial3D:
	var image: Image = Image.create_empty(256, 64, true, Image.FORMAT_RGB8)
	image.fill(base)
	image.fill_rect(Rect2i(0, 20, 256, 26), print_color)
	image.fill_rect(Rect2i(0, 8, 256, 3), print_color)
	image.fill_rect(Rect2i(0, 54, 256, 3), print_color)
	var spacing: float = 256.0 / repeats
	for index: int in repeats:
		var middle := Vector2((index + 0.5) * spacing, 33.0)
		for x: int in range(-9, 10):
			for y: int in range(-9, 10):
				if x * x + y * y <= 81:
					image.set_pixel(int(middle.x) + x, int(middle.y) + y, base)
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = 0.55
	return material


# Perfil (radio, altura) de abajo hacia arriba por fuera, girado alrededor de Y.
static func _lathe(mesh: ArrayMesh, profile: Array[Vector2], material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in profile.size() - 1:
		var low: Vector2 = profile[index]
		var high: Vector2 = profile[index + 1]
		var along: Vector2 = (high - low).normalized()
		var slope := Vector2(along.y, -along.x)
		for segment: int in SEGMENTS:
			var from: float = float(segment) / SEGMENTS
			var to: float = float(segment + 1) / SEGMENTS
			var v0: float = float(index) / profile.size()
			var v1: float = float(index + 1) / profile.size()
			for corner: Array in [[from, low, v0], [to, high, v1], [from, high, v1],
					[from, low, v0], [to, low, v0], [to, high, v1]]:
				var angle: float = corner[0] * TAU
				var side := Vector3(cos(angle), 0.0, sin(angle))
				var point: Vector2 = corner[1]
				tool.set_normal(side * slope.x + Vector3.UP * slope.y)
				tool.set_uv(Vector2(corner[0], corner[2]))
				tool.add_vertex(side * point.x + Vector3.UP * point.y)
	_commit(mesh, tool, material)


static func _band(mesh: ArrayMesh, radius: float, bottom: float, top: float,
		material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment: int in SEGMENTS:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0),
				Vector2(1, 0), Vector2(1, 1)]:
			var turn: float = (segment + corner.x) / SEGMENTS
			var side := Vector3(cos(turn * TAU), 0.0, sin(turn * TAU))
			tool.set_normal(side)
			tool.set_uv(Vector2(turn, 1.0 - corner.y))
			tool.add_vertex(side * radius + Vector3.UP * lerpf(bottom, top, corner.y))
	_commit(mesh, tool, material)


static func _ball(mesh: ArrayMesh, radius: float, material: Material, rough: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var arrays: Array = sphere.get_mesh_arrays()
	if rough > 0.0:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.9 / radius
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for index: int in points.size():
			var point: Vector3 = points[index]
			# La costura de la nuez, además de los surcos.
			var seam: float = 0.05 * exp(-pow(point.x / radius * 9.0, 2.0))
			points[index] = point * (1.0 - rough * 0.5
					+ rough * noise.get_noise_3dv(point) + seam)
		arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func _box(mesh: ArrayMesh, center: Vector3, size: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	_append(mesh, box, Transform3D(Basis.IDENTITY, center), material)


# Círculo impreso en las dos caras grandes de una caja.
static func _disc(mesh: ArrayMesh, center: Vector3, radius: float, depth: float,
		material: Material) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = depth
	disc.radial_segments = 32
	disc.rings = 1
	_append(mesh, disc, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), center), material)


# Techo a dos aguas y pestaña del cartón de leche.
static func _gable(mesh: ArrayMesh, size: Vector3, material: Material) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(size.x, size.y * 0.14, size.z)
	_append(mesh, prism, Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.37, 0)), material)
	_box(mesh, Vector3(0, size.y * 0.46, 0), Vector3(0.14, size.y * 0.08, size.z), material)


static func _append(mesh: ArrayMesh, source: PrimitiveMesh, placement: Transform3D,
		material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.append_from(source, 0, placement)
	_commit(mesh, tool, material)


static func _commit(mesh: ArrayMesh, tool: SurfaceTool, material: Material) -> void:
	tool.generate_tangents()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
