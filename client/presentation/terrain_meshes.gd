extends RefCounted
## Mallas de las lomas y los cartones del terreno sorpresa. Siguen la forma de la colisión
## (TerrainLayout.create_bodies) con menos de 0,3 u de diferencia.

const TerrainLayout: GDScript = preload("res://content/tracks/terrain_layout.gd")
const MoundShader: Shader = preload("res://presentation/mound.gdshader")
const CardboardShader: Shader = preload("res://presentation/cardboard.gdshader")

## Aspectos de la loma: tonos y lo que lleva encima (cantidad, forma, color, tamaño).
const MOUNDS: Dictionary[StringName, Dictionary] = {
	&"earth": {"base": Color(0.42, 0.26, 0.13), "patch": Color(0.24, 0.38, 0.08),
			"patch_amount": 0.01, "speck": 0.03, "bits": [
				[12, "tuft", Color(0.3, 0.46, 0.1), 0.6],
				[18, "pebble", Color(0.55, 0.52, 0.46), 0.26]]},
	&"soil": {"base": Color(0.38, 0.23, 0.12), "speck": 0.03, "bits": [
				[40, "pebble", Color(0.34, 0.2, 0.1), 0.42],
				[6, "pebble", Color(0.72, 0.66, 0.55), 0.16]]},
	&"sand": {"base": Color(0.78, 0.62, 0.38), "speck": 0.08, "grain": 0.7, "bits": [
				[14, "pebble", Color(0.62, 0.5, 0.36), 0.2]]},
	&"flour": {"base": Color(0.98, 0.95, 0.87), "speck": 0.0, "grain": 0.6, "rough": 1.0, "bits": [
				[20, "pebble", Color(0.95, 0.93, 0.88), 0.22]]},
	&"sugar": {"base": Color(0.92, 0.92, 0.9), "speck": 0.14, "rough": 0.3, "bits": [
				[70, "crystal", Color(0.97, 0.98, 1.0), 0.16]]},
	&"sawdust": {"base": Color(0.7, 0.5, 0.27), "speck": 0.09, "bits": [
				[80, "chip", Color(0.82, 0.64, 0.38), 0.3]]},
	&"blanket": {"base": Color(0.2, 0.38, 0.62), "speck": 0.0, "grain": 0.35, "checks": 1.0,
			"folds": 0.22, "bits": []},
}
## Tonos de las mantas y trapos, para que no sean siempre iguales.
const CLOTHS: Array[Color] = [Color(0.2, 0.38, 0.62), Color(0.66, 0.2, 0.16),
		Color(0.24, 0.5, 0.38)]
const RINGS: int = 12
const SEGMENTS: int = 48
## Grosor visible del cartón.
const SHEET: float = 0.14
const SKIRT: float = 0.3

var _materials: Dictionary = {}
var _bits: Dictionary = {}
var _noise: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	_noise.frequency = 0.45


## Nodo de la loma en el origen de la pieza.
func mound(piece: TerrainPiece, look: StringName, choice: int) -> Node3D:
	var style: Dictionary = MOUNDS[look]
	var node := MeshInstance3D.new()
	node.mesh = _mound_mesh(piece, style.get("folds", 0.0))
	node.material_override = mound_material(look, choice)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var random := RandomNumberGenerator.new()
	random.seed = choice
	for bit: Array in style["bits"]:
		node.add_child(_scatter(piece, random, bit[0], bit[1], bit[2], bit[3]))
	return node


func mound_material(look: StringName, choice: int) -> ShaderMaterial:
	var style: Dictionary = MOUNDS[look]
	var base: Color = CLOTHS[choice % CLOTHS.size()] if look == &"blanket" else style["base"]
	var key: String = "%s %s" % [look, base]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = MoundShader
		material.set_shader_parameter(&"base", base)
		material.set_shader_parameter(&"patch_color", style.get("patch", base))
		material.set_shader_parameter(&"patch_amount", style.get("patch_amount", 0.0))
		material.set_shader_parameter(&"speck_amount", style["speck"])
		material.set_shader_parameter(&"grain", style.get("grain", 1.0))
		material.set_shader_parameter(&"rough", style.get("rough", 0.9))
		material.set_shader_parameter(&"checks", style.get("checks", 0.0))
		_materials[key] = material
	return _materials[key]


func cardboard_material(piece: TerrainPiece) -> ShaderMaterial:
	var key: String = "cardboard %s %s" % [piece.radius, piece.half_width()]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = CardboardShader
		material.set_shader_parameter(&"half_size", Vector2(piece.radius, piece.half_width()))
		_materials[key] = material
	return _materials[key]


# Altura visible sobre el piso: la de la colisión más el relieve.
func _height(piece: TerrainPiece, angle: float, dist: float, folds: float) -> float:
	var along: float = clampf(dist / piece.edge(angle), 0.0, 1.0)
	var at := Vector2(cos(angle), sin(angle)) * dist
	var relief: float = _noise.get_noise_2d(piece.position.x + at.x * 2.0,
			piece.position.z + at.y * 2.0) * 0.14
	if folds > 0.0:
		relief += folds * sin(at.x * 2.1 + sin(at.y * 1.3) * 2.0) * sin(at.y * 0.9 + 1.0)
	return TerrainLayout.LIFT + 0.02 + piece.mound_height_at(angle, dist) \
			+ relief * (1.0 - along * along)


func _mound_mesh(piece: TerrainPiece, folds: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# El verde del color lleva la altura, para sombrear el pie y aclarar la cima.
	tool.set_color(Color.WHITE)
	tool.add_vertex(Vector3(0.0, _height(piece, 0.0, 0.0, folds), 0.0))
	for ring: int in RINGS + 1:
		for index: int in SEGMENTS:
			var angle: float = TAU * index / SEGMENTS
			var dist: float = piece.edge(angle) * mini(ring + 1, RINGS) / RINGS
			var alpha: float = 1.0 if ring < RINGS - 1 else (0.75 if ring < RINGS else 0.15)
			if ring == RINGS:
				dist += SKIRT
			var height: float = _height(piece, angle, dist, folds) if ring < RINGS - 1 \
					else TerrainLayout.LIFT + 0.02
			tool.set_color(Color(1, height / piece.mound_height(), 1, alpha))
			tool.add_vertex(Vector3(cos(angle) * dist, height, sin(angle) * dist))
	for index: int in SEGMENTS:
		var next: int = (index + 1) % SEGMENTS
		tool.add_index(0)
		tool.add_index(1 + index)
		tool.add_index(1 + next)
		for ring: int in RINGS:
			var inner: int = 1 + ring * SEGMENTS
			var outer: int = inner + SEGMENTS
			for corner: int in [inner + index, outer + index, outer + next, inner + index,
					outer + next, inner + next]:
				tool.add_index(corner)
	tool.generate_normals()
	return tool.commit()


# Pasto, piedritas, virutas o cristales repartidos sobre la loma.
func _scatter(piece: TerrainPiece, random: RandomNumberGenerator, count: int, shape: String,
		color: Color, size: float) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _bit(shape, color)
	multi.instance_count = count
	for index: int in count:
		var angle: float = random.randf() * TAU
		var dist: float = piece.edge(angle) * sqrt(random.randf()) * 1.02
		var at := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		at.y = _height(piece, angle, dist, 0.0)
		var turn := Basis(Vector3.UP, random.randf() * TAU)
		if shape != "tuft":
			turn *= Basis(Vector3.RIGHT, random.randf_range(-0.5, 0.5))
		multi.set_instance_transform(index, Transform3D(
				turn.scaled(Vector3.ONE * size * random.randf_range(0.6, 1.4)), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 90.0
	return node


# De tamaño 1: la escala de cada instancia la lleva a su medida.
func _bit(shape: String, color: Color) -> Mesh:
	var key: String = "%s %s" % [shape, color]
	if _bits.has(key):
		return _bits[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.15 if shape == "crystal" else 0.85
	var mesh: Mesh
	match shape:
		"tuft":
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for blade: int in 5:
				var turn := Basis(Vector3.UP, blade * 1.3)
				var lean: Vector3 = turn * Vector3(0.4, 1.0 + 0.3 * (blade % 2), 0.0)
				for point: Vector3 in [turn * Vector3(0.05, 0.0, 0.1), lean,
						turn * Vector3(0.05, 0.0, -0.1)]:
					tool.set_normal(Vector3.UP)
					tool.add_vertex(point)
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh = tool.commit()
		"chip":
			var box := BoxMesh.new()
			box.size = Vector3(1.0, 0.18, 0.55)
			mesh = box
		"crystal":
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE * 0.8
			mesh = cube
		_:
			var ball := SphereMesh.new()
			ball.radius = 0.5
			ball.height = 0.7
			ball.radial_segments = 7
			ball.rings = 3
			mesh = ball
	mesh.surface_set_material(0, material) if mesh is ArrayMesh \
			else mesh.set(&"material", material)
	_bits[key] = mesh
	return mesh


## Nodo del cartón en el origen de la pieza: la cara de arriba y el canto.
func cardboard(piece: TerrainPiece) -> Node3D:
	var forward: Vector3 = piece.forward()
	var across: Vector3 = forward.cross(Vector3.UP)
	var length: float = piece.radius
	var width: float = piece.half_width()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at: Callable = func(x: float, z: float, y: float) -> Array:
		return [forward * x + across * z + Vector3.UP * (TerrainLayout.LIFT + y), Vector2(x, z)]
	var base: Array = [at.call(-length, width, SHEET), at.call(length, width, SHEET),
			at.call(length, -width, SHEET), at.call(-length, -width, SHEET)]
	var faces: Array = [base]
	if piece.raised():
		var chamfer: float = TerrainPiece.CARDBOARD_CHAMFER
		var high: float = TerrainPiece.CARDBOARD_LIP + SHEET * 0.5
		var right: Array = at.call(length - chamfer, width - chamfer, high)
		var left: Array = at.call(length - chamfer, chamfer - width, high)
		# La lengüeta levantada, sus dos costados y el doblez hasta el piso.
		faces = [[base[0], right, left, base[3]], [base[0], base[1], right],
				[right, base[1], base[2], left], [left, base[2], base[3]]]
	for face: Array in faces:
		for corner: int in range(1, face.size() - 1):
			var points: Array = [face[0], face[corner], face[corner + 1]]
			var normal: Vector3 = (points[2][0] - points[0][0]) \
					.cross(points[1][0] - points[0][0]).normalized()
			# Godot toma como frente el sentido horario: si mira abajo, se invierte.
			if normal.y < 0.0:
				normal = -normal
				points = [points[0], points[2], points[1]]
			for point: Array in points:
				tool.set_color(Color.WHITE)
				tool.set_normal(normal)
				tool.set_uv(point[1])
				tool.add_vertex(point[0])
	var run: float = 0.0
	for index: int in 4:
		var from: Vector3 = base[index][0]
		var to: Vector3 = base[(index + 1) % 4][0]
		var next: float = run + from.distance_to(to)
		var out: Vector3 = (to - from).cross(Vector3.UP).normalized()
		if out.dot(from + to) < 0.0:
			out = -out
		var low: Vector3 = Vector3.DOWN * SHEET
		var corners: Array = [[from, Vector2(run, 0)], [to, Vector2(next, 0)],
				[to + low, Vector2(next, 1)], [from, Vector2(run, 0)],
				[to + low, Vector2(next, 1)], [from + low, Vector2(run, 1)]]
		for first: int in [0, 3]:
			var turned: bool = (corners[first + 2][0] - corners[first][0]) \
					.cross(corners[first + 1][0] - corners[first][0]).dot(out) < 0.0
			for step: int in ([0, 2, 1] if turned else [0, 1, 2]):
				tool.set_color(Color.BLACK)
				tool.set_normal(out)
				tool.set_uv(corners[first + step][1])
				tool.add_vertex(corners[first + step][0])
		run = next
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = cardboard_material(piece)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node
