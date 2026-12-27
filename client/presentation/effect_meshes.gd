extends RefCounted
## Mallas y materiales de los efectos (RF-84). Las arma `effects.gd` una sola vez.
## Donde el material usa el color por vértice, cada pieza toma además el color de su instancia.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const SmokeShader: Shader = preload("res://presentation/fx_smoke.gdshader")
const FireShader: Shader = preload("res://presentation/fx_fire.gdshader")
const SparkShader: Shader = preload("res://presentation/fx_spark.gdshader")
const SmokeSheet: Texture2D = preload("res://assets/effects/smoke.png")
const FireSheet: Texture2D = preload("res://assets/effects/explosion.png")

const CORK: Color = Color("#B98A57")


static func spark() -> Mesh:
	var material := ShaderMaterial.new()
	material.shader = SparkShader
	material.render_priority = 3
	var quad := QuadMesh.new()
	quad.material = material
	return quad


## Plano de una nube animada; `priority` ordena polvo, humo y fuego.
static func cloud(fire: bool, priority: int) -> Mesh:
	var material := ShaderMaterial.new()
	material.shader = FireShader if fire else SmokeShader
	material.set_shader_parameter("flipbook", FireSheet if fire else SmokeSheet)
	material.set_shader_parameter("columns", 8.0 if fire else 6.0)
	material.render_priority = priority
	var quad := QuadMesh.new()
	quad.material = material
	return quad


## Chapa arrancada: borde irregular y abollada, pintada por fuera y metal desnudo por dentro y
## en los cantos.
static func panel(seed_value: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var columns: int = 7
	var rows: int = 6
	var dents: Array[Vector3] = []
	for i: int in 3:
		dents.append(Vector3(random.randf_range(-0.35, 0.35), random.randf_range(-0.3, 0.3),
				random.randf_range(-0.1, 0.07)))
	var bend: float = random.randf_range(0.25, 0.6)
	var points: Array[Vector3] = []
	for row: int in rows + 1:
		for column: int in columns + 1:
			var x: float = float(column) / columns - 0.5
			var z: float = (float(row) / rows - 0.5) * 0.75
			# Los bordes quedan mordidos.
			if column == 0 or column == columns:
				x *= random.randf_range(0.55, 1.15)
			if row == 0 or row == rows:
				z *= random.randf_range(0.5, 1.2)
			var y: float = -bend * x * x + random.randf_range(-0.012, 0.012)
			for dent: Vector3 in dents:
				y += dent.z * exp(-Vector2(x - dent.x, z - dent.y).length_squared() * 40.0)
			points.append(Vector3(x, y, z))
	var normals: Array[Vector3] = []
	for row: int in rows + 1:
		for column: int in columns + 1:
			var across: Vector3 = points[row * (columns + 1) + mini(column + 1, columns)] \
					- points[row * (columns + 1) + maxi(column - 1, 0)]
			var along: Vector3 = points[mini(row + 1, rows) * (columns + 1) + column] \
					- points[maxi(row - 1, 0) * (columns + 1) + column]
			normals.append(along.cross(across).normalized())
	var paint := _begin()
	var metal := _begin()
	var thickness := Vector3(0, 0.028, 0)
	for row: int in rows:
		for column: int in columns:
			var a: int = row * (columns + 1) + column
			var ids: Array[int] = [a, a + 1, a + columns + 2, a + columns + 1]
			var edge: bool = row == 0 or column == 0 or row == rows - 1 or column == columns - 1
			# En algunos bordes la pintura saltó.
			var outer: SurfaceTool = metal if edge and random.randf() < 0.22 else paint
			var top: Array = []
			var up: Array = []
			var bottom: Array = []
			var down: Array = []
			for id: int in ids:
				top.append(points[id])
				up.append(normals[id])
				bottom.append(points[id] - thickness)
				down.append(-normals[id])
			_quad(outer, top, up)
			_quad(metal, bottom, down)
	var rim: Array[int] = []
	for column: int in columns:
		rim.append(column)
	for row: int in rows:
		rim.append(row * (columns + 1) + columns)
	for column: int in range(columns, 0, -1):
		rim.append(rows * (columns + 1) + column)
	for row: int in range(rows, 0, -1):
		rim.append(row * (columns + 1))
	for index: int in rim.size():
		var from: Vector3 = points[rim[index]]
		var to: Vector3 = points[rim[(index + 1) % rim.size()]]
		var out: Vector3 = ((from + to) * Vector3(0.5, 0.0, 0.5)).normalized()
		_quad(metal, [from, to, to - thickness, from - thickness], _same(out))
	var lacquer := _tinted(0.28)
	lacquer.metallic = 0.3
	lacquer.clearcoat_enabled = true
	lacquer.clearcoat = 0.8
	paint.set_material(lacquer)
	var bare := StandardMaterial3D.new()
	bare.albedo_color = Color("#8D9096")
	bare.metallic = 0.85
	bare.roughness = 0.38
	metal.set_material(bare)
	return metal.commit(paint.commit())


## Trozo plano de vidrio ahumado roto.
static func shard() -> ArrayMesh:
	var outline: Array[Vector3] = [Vector3(-0.5, 0, -0.12), Vector3(-0.08, 0, -0.34),
			Vector3(0.44, 0, -0.05), Vector3(0.12, 0, 0.06), Vector3(-0.05, 0, 0.4)]
	var tool := _begin()
	var thick := Vector3(0, 0.035, 0)
	for index: int in outline.size():
		var a: Vector3 = outline[index]
		var b: Vector3 = outline[(index + 1) % outline.size()]
		_triangle(tool, [Vector3.ZERO, a, b], [Vector3.UP, Vector3.UP, Vector3.UP])
		var out: Vector3 = (a + b).normalized()
		_quad(tool, [a, b, b - thick, a - thick], _same(out))
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.26, 0.3, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.03
	material.metallic_specular = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()


## Rueda de goma con llanta cromada, de radio 0,5.
static func wheel() -> ArrayMesh:
	var tire := TorusMesh.new()
	tire.inner_radius = 0.24
	tire.outer_radius = 0.5
	tire.rings = 20
	tire.ring_segments = 10
	var mesh: ArrayMesh = _merge([[tire,
			Transform3D(Basis.from_scale(Vector3(1, 1.25, 1)), Vector3.ZERO)]], ToyPalette.rubber())
	return _merge([[_cylinder(0.27, 0.2), Transform3D.IDENTITY],
			[_cylinder(0.08, 0.36), Transform3D.IDENTITY]], ToyPalette.chrome(), mesh)


## Eje de alambre con sus puntas.
static func axle() -> ArrayMesh:
	return _merge([[_cylinder(0.035, 1.0), Transform3D.IDENTITY],
			[_cylinder(0.09, 0.07), Transform3D(Basis.IDENTITY, Vector3(0, 0.48, 0))],
			[_cylinder(0.09, 0.07), Transform3D(Basis.IDENTITY, Vector3(0, -0.48, 0))]],
			ToyPalette.chrome())


## Tornillo de cabeza ranurada.
static func screw() -> ArrayMesh:
	var mesh: ArrayMesh = _merge([
			[_cylinder(0.36, 0.18), Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0))],
			[_cylinder(0.14, 0.8), Transform3D(Basis.IDENTITY, Vector3(0, -0.08, 0))]],
			ToyPalette.chrome())
	var slot := BoxMesh.new()
	slot.size = Vector3(0.52, 0.04, 0.1)
	return _merge([[slot, Transform3D(Basis.IDENTITY, Vector3(0, 0.49, 0))]],
			ToyPalette.rubber(), mesh)


static func washer() -> ArrayMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.26
	torus.outer_radius = 0.5
	torus.rings = 16
	torus.ring_segments = 6
	return _merge([[torus, Transform3D(Basis.from_scale(Vector3(1, 0.4, 1)), Vector3.ZERO)]],
			ToyPalette.chrome())


## Trozo de corcho: forma irregular y grano de varios tonos.
static func cork_chunk(seed_value: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 9
	sphere.rings = 5
	var arrays: Array = sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Los vértices repetidos de las uniones se deforman igual.
	var moved: Dictionary[Vector3i, Vector3] = {}
	for index: int in vertices.size():
		var key := Vector3i((vertices[index] * 100.0).round())
		if not moved.has(key):
			moved[key] = vertices[index] * random.randf_range(0.6, 1.35) * Vector3(1.0, 0.75, 0.9)
		vertices[index] = moved[key]
	var tool := _begin()
	for first: int in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[first]]
		var b: Vector3 = vertices[indices[first + 1]]
		var c: Vector3 = vertices[indices[first + 2]]
		var normal: Vector3 = (c - a).cross(b - a)
		if normal.length_squared() < 1e-8:
			continue
		var shade: float = random.randf_range(0.65, 1.15)
		tool.set_color(Color(shade, shade * random.randf_range(0.94, 1.03), shade * 0.95))
		for point: Vector3 in [a, b, c]:
			tool.set_normal(normal.normalized())
			tool.add_vertex(point)
	tool.set_material(_tinted(0.95))
	return tool.commit()


## Gota de pegamento o de jabón.
static func drop(alpha: bool) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 10
	sphere.rings = 5
	var material := _tinted(0.04)
	material.metallic_specular = 0.8
	if alpha:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.rim_enabled = true
	return _merge([[sphere, Transform3D.IDENTITY]], material)


## Hilo viscoso: fino al medio y con gotas en las puntas, de largo 1 sobre Y.
static func strand() -> ArrayMesh:
	var profile: Array[float] = [0.0, 0.035, 0.026, 0.016, 0.013, 0.012, 0.016, 0.032, 0.07,
			0.06, 0.0]
	var tool := _begin()
	var segments: int = 7
	for ring: int in profile.size() - 1:
		for segment: int in segments:
			var points: Array = []
			var normals: Array = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var turn: float = TAU * (segment + corner.x) / segments
				var side := Vector3(cos(turn), 0.0, sin(turn))
				var index: int = ring + corner.y
				var height: float = float(index) / (profile.size() - 1) - 0.5
				# Una comba leve: un hilo nunca queda recto.
				var sag := Vector3(0.09 * (1.0 - 4.0 * height * height), height, 0.0)
				points.append(side * profile[index] + sag)
				normals.append(side)
			_quad(tool, points, normals)
	tool.set_material(_wet())
	return tool.commit()


## Mancha aplastada de borde irregular, de radio 0,5.
static func splat(seed_value: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var count: int = 28
	var rim: Array[float] = []
	for index: int in count:
		# Borde ondulado, con lóbulos redondeados.
		var turn: float = TAU * index / count
		rim.append(0.34 + 0.07 * sin(turn * 3.0 + seed_value) + 0.05 * sin(turn * 5.0
				+ seed_value * 2.0) + random.randf_range(-0.015, 0.015))
	var tool := _begin()
	for index: int in count:
		var ring: Array = []
		var slopes: Array = []
		for step: int in 2:
			var at: int = (index + step) % count
			var turn: float = TAU * at / count
			var side := Vector3(cos(turn), 0.0, sin(turn))
			ring.append(side * rim[at])
			slopes.append((side * 0.9 + Vector3.UP * 0.5).normalized())
		var inner_a: Vector3 = ring[0] * 0.7 + Vector3(0, 0.055, 0)
		var inner_b: Vector3 = ring[1] * 0.7 + Vector3(0, 0.055, 0)
		_quad(tool, [ring[0], ring[1], inner_b, inner_a],
				[slopes[0], slopes[1], Vector3.UP, Vector3.UP])
		_triangle(tool, [inner_a, inner_b, Vector3(0, 0.07, 0)],
				[Vector3.UP, Vector3.UP, Vector3.UP])
	tool.set_material(_wet())
	return tool.commit()


## Retazo curvo de película de jabón, con irisación.
static func film() -> ArrayMesh:
	var tool := _begin()
	var steps: int = 4
	for row: int in steps:
		for column: int in steps:
			var points: Array = []
			var normals: Array = []
			var colors: Array[Color] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u: float = float(column + corner.x) / steps - 0.5
				var v: float = float(row + corner.y) / steps - 0.5
				var taper: float = 1.0 - absf(v) * 1.3
				points.append(Vector3(u * taper, -(u * u + v * v) * 0.6, v))
				normals.append(Vector3(u, 0.8, v).normalized())
				colors.append(Color.from_hsv(fposmod(0.55 + u * 0.7 + v * 0.4, 1.0), 0.45, 1.0,
						clampf(1.0 - 1.7 * maxf(absf(u), absf(v)), 0.1, 0.55)))
			for index: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(colors[index])
				tool.set_normal(normals[index] as Vector3)
				tool.add_vertex(points[index] as Vector3)
	var material := _tinted(0.03)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.metallic_specular = 1.0
	tool.set_material(material)
	return tool.commit()


## Casco de cápsula: casquete de plástico con su labio, de radio 0,5.
static func shell(clear: bool) -> ArrayMesh:
	var tool := _begin()
	var rings: int = 7
	var segments: int = 20
	for ring: int in rings:
		for segment: int in segments:
			var corners: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var tilt: float = lerpf(PI * 0.06, PI * 0.5, float(ring + corner.y) / rings)
				var turn: float = TAU * (segment + corner.x) / segments
				corners.append(Vector3(cos(turn) * cos(tilt), sin(tilt), sin(turn) * cos(tilt)))
			_quad(tool, [corners[0] * 0.5, corners[1] * 0.5, corners[2] * 0.5, corners[3] * 0.5],
					corners)
	var material := _tinted(0.05 if clear else 0.25)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.clearcoat_enabled = true
	if clear:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.metallic_specular = 0.9
	tool.set_material(material)
	var lip := TorusMesh.new()
	lip.inner_radius = 0.455
	lip.outer_radius = 0.505
	lip.rings = 20
	lip.ring_segments = 6
	return _merge([[lip, Transform3D(Basis.IDENTITY, Vector3(0, 0.094, 0))]], material,
			tool.commit())


## Aro de la cápsula.
static func ring() -> ArrayMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.43
	torus.outer_radius = 0.53
	torus.rings = 24
	torus.ring_segments = 8
	return _merge([[torus, Transform3D.IDENTITY]], _tinted(0.3))


## Papelito doblado.
static func paper() -> ArrayMesh:
	var tool := _begin()
	for side: float in [-1.0, 1.0]:
		var normal := Vector3(-side * 0.3, 1.0, 0.0).normalized()
		_quad(tool, [Vector3(0, 0, -0.3), Vector3(side * 0.5, 0.14, -0.3),
				Vector3(side * 0.5, 0.14, 0.3), Vector3(0, 0, 0.3)], _same(normal))
	var material := _tinted(0.9)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()


static func _tinted(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


static func _wet() -> StandardMaterial3D:
	var material := _tinted(0.04)
	material.metallic_specular = 0.8
	material.clearcoat_enabled = true
	material.clearcoat_roughness = 0.05
	return material


static func _cylinder(radius: float, height: float) -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 14
	cylinder.rings = 0
	return cylinder


## Une partes (malla y transformación) en una superficie nueva de `into`.
static func _merge(parts: Array, material: Material, into: ArrayMesh = null) -> ArrayMesh:
	var tool := SurfaceTool.new()
	for part: Array in parts:
		tool.append_from(part[0] as Mesh, 0, part[1] as Transform3D)
	tool.set_material(material)
	return tool.commit(into)


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _same(normal: Vector3) -> Array[Vector3]:
	return [normal, normal, normal, normal]


static func _quad(tool: SurfaceTool, points: Array, normals: Array) -> void:
	_triangle(tool, [points[0], points[1], points[2]], [normals[0], normals[1], normals[2]])
	_triangle(tool, [points[0], points[2], points[3]], [normals[0], normals[2], normals[3]])


## Ordena los vértices para que la cara de frente sea la de sus normales.
static func _triangle(tool: SurfaceTool, points: Array, normals: Array) -> void:
	var a: Vector3 = points[0]
	var face: Vector3 = (points[1] as Vector3 - a).cross(points[2] as Vector3 - a)
	var order: Array[int] = [0, 1, 2]
	if face.dot((normals[0] as Vector3) + (normals[1] as Vector3) + (normals[2] as Vector3)) > 0.0:
		order = [0, 2, 1]
	for index: int in order:
		tool.set_normal((normals[index] as Vector3).normalized())
		tool.add_vertex(points[index] as Vector3)
