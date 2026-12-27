extends SceneTree
## Genera la escena visual de la Cocina (sin colisiones ni scripts) lista para hornear la luz.
## Uso: godot --path client --script res://tools/bake_track.gd (con ventana: lee mallas y
## texturas de la GPU). El horneado lo hace addons/bake_track; ver tools/bake_track.ps1.

const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Dressing: GDScript = preload("res://tools/kitchen_dressing.gd")

const MESH_DIR: String = "res://content/tracks/kitchen/kitchen_baked_meshes"
const TEXTURE_PATH: String = "res://assets/kitchen/textures/%s_%s.png"

## Familias de material: unidades que cubre la textura, rugosidad, metálico y barniz.
const FAMILIES: Dictionary[String, Dictionary] = {
	"floor": {"units": 48.0, "roughness": 0.35, "metallic": 0.0, "clearcoat": 0.0},
	"wood": {"units": 24.0, "roughness": 0.45, "metallic": 0.0, "clearcoat": 0.2},
	"paper": {"units": 16.0, "roughness": 0.9, "metallic": 0.0, "clearcoat": 0.0},
	"steel": {"units": 16.0, "roughness": 0.35, "metallic": 1.0, "clearcoat": 0.0},
	"plaster": {"units": 32.0, "roughness": 0.95, "metallic": 0.0, "clearcoat": 0.0},
	"ceramic": {"units": 24.0, "roughness": 0.2, "metallic": 0.0, "clearcoat": 0.3},
	"stone": {"units": 24.0, "roughness": 0.55, "metallic": 0.0, "clearcoat": 0.0},
	"cloth": {"units": 8.0, "roughness": 0.95, "metallic": 0.0, "clearcoat": 0.0},
	"painted": {"units": 24.0, "roughness": 0.6, "metallic": 0.0, "clearcoat": 0.0},
}
## Colores (hex sin #) de cada familia; los que no figuran son "painted".
const FAMILY_COLORS: Dictionary[String, Array] = {
	"wood": ["b98a5e", "8c6b4e", "d2b48c", "ad8057"],
	"steel": ["a3a8ab", "5f656a", "8d9498", "868d91", "c5c8ca"],
	"ceramic": ["f1eee6", "a9bcc9"],
	"paper": ["b39670", "8f7759", "938a7e", "8b8276", "a88c68"],
	"plaster": ["cfc8ba"],
	"stone": ["9c9890", "99969c", "928f95"],
}
## Calzada de repasador y camino de mesa: solo en mallas de triángulos.
const CLOTH_ROADS: Array[String] = ["8e9c86", "c9cbb8", "8796a3", "7f8e9b"]

## Unidades por téxel del mapa de luz.
const TEXEL_START: float = 0.4
const TEXEL_REST: float = 1.2
const TEXEL_WALL: float = 3.0
## Sector de salida, en planta.
const START_SECTOR: Rect2 = Rect2(-140.0, 80.0, 290.0, 66.0)
## Lado de los bloques en que se agrupan las mallas, para descartar lo que no se ve.
const CHUNK: float = 120.0
const BEVEL: float = 0.3
const BEVEL_RATIO: float = 0.12
const SMOOTH_ANGLE: float = 35.0
## Mallas cuyas caras ya miran hacia afuera.
const KEEP_WINDING: StringName = &"keep_winding"

## Geometría acumulada de un bloque, que termina en una sola malla.
class Block:
	var family: String
	var shadow: bool
	var texel: float
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()


var _track: Kitchen
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _blocks: Dictionary[String, Block] = {}
var _materials: Dictionary[String, StandardMaterial3D] = {}


func _initialize() -> void:
	await process_frame
	_random.seed = 5
	_track = (load("res://content/tracks/kitchen/kitchen.tscn") as PackedScene).instantiate()
	root.add_child(_track)
	_track.build()
	_track.definition.prepare()
	_add_caps()
	var baked := Node3D.new()
	baked.name = "KitchenBaked"
	root.add_child(baked)
	_prepare_mesh_dir()
	_convert_geometry(baked)
	var props: Dictionary[String, Mesh] = Dressing.load_meshes()
	_add_sticks(props)
	_add_floor(baked)
	_save_blocks(baked)
	_add_dressing(baked, props)
	_add_light_nodes(baked)
	var packed := PackedScene.new()
	_own(baked, baked)
	var error: Error = packed.pack(baked)
	if error == OK:
		error = ResourceSaver.save(packed, Kitchen.BAKED_SCENE)
	if error != OK:
		printerr("No se pudo guardar la escena: %s" % error_string(error))
	print("Escena generada: %d bloques" % _blocks.size())
	quit(0 if error == OK else 1)


# Listones del borde en el sector de salida: van al mapa de luz con el resto de la madera.
func _add_sticks(props: Dictionary[String, Mesh]) -> void:
	for stick: Dictionary in Dressing.sticks(_track):
		var arrays: Array = props[stick["mesh"]].surface_get_arrays(0)
		var placement: Transform3D = stick["placement"]
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var turn: Basis = placement.basis.orthonormalized()
		for index: int in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			vertices.append(placement * (arrays[Mesh.ARRAY_VERTEX][index] as Vector3))
			normals.append(turn * (arrays[Mesh.ARRAY_NORMAL][index] as Vector3))
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var shift := Vector2(_random.randf(), _random.randf())
		for index: int in uvs.size():
			uvs[index] += shift
		_append("wood", true, TEXEL_START, placement.origin, vertices, normals, uvs,
				stick["color"], arrays[Mesh.ARRAY_INDEX])


# Migas y objetos chicos: densos en el sector de salida, ralos en el resto del piso.
func _add_dressing(baked: Node3D, props: Dictionary[String, Mesh]) -> void:
	for label: String in props:
		if label.begins_with("Rim"):
			continue
		var mesh: Mesh = props[label].duplicate()
		for surface: int in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface).duplicate() as StandardMaterial3D
			# Colores por vértice en lineal, como los escribe Blender en glTF.
			material.vertex_color_use_as_albedo = true
			mesh.surface_set_material(surface, material)
		var path: String = MESH_DIR.path_join("objeto_%s.res" % label.to_lower())
		ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		mesh.take_over_path(path)
		props[label] = mesh
	Dressing.add_loose(baked, props)
	Dressing.add_crumbs(baked, props, Rect2(-130.0, 90.0, 270.0, 42.0), 46, 23)
	Dressing.add_crumbs(baked, props, Rect2(Room.WEST + 10.0, -80.0, 330.0, 165.0), 50, 24)


func _own(node: Node, owner_node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)


func _prepare_mesh_dir() -> void:
	DirAccess.make_dir_recursive_absolute(MESH_DIR)
	for file: String in DirAccess.get_files_at(MESH_DIR):
		DirAccess.remove_absolute(MESH_DIR.path_join(file))


func _convert_geometry(baked: Node3D) -> void:
	for child: Node in _track.get_children():
		if child is MultiMeshInstance3D:
			_convert_multimesh(child)
		elif child is MeshInstance3D:
			_convert_mesh(child, baked)


# La rampa y los extremos del borde abierto son huecos: por dentro el mapa de luz queda
# negro. Se cierran solo en lo visual, con las caras ya orientadas hacia afuera.
func _add_caps() -> void:
	var track: TrackDefinition = _track.definition
	var start: float = Road.ramp_start(track)
	var step: float = Road.RAMP_LENGTH / 7.0
	var sides := PackedVector3Array()
	for index: int in 7:
		var from: float = start + index * step
		var low: float = Road.RAMP_HEIGHT * index / 7.0
		var high: float = Road.RAMP_HEIGHT * (index + 1) / 7.0
		for side: float in [-1.0, 1.0]:
			var lateral: float = side * (Road.HALF_WIDTH - 0.01)
			var a: Vector3 = _track.at(from, lateral, 0.0)
			var b: Vector3 = _track.at(from + step, lateral, 0.0)
			var c: Vector3 = _track.at(from + step, lateral, high)
			var d: Vector3 = _track.at(from, lateral, low)
			if side > 0.0:
				Kitchen.add_quad(sides, a, d, c, b)
			else:
				Kitchen.add_quad(sides, a, b, c, d)
	_track.add_faces(sides, Colors.CARDBOARD_DARK).set_meta(KEEP_WINDING, true)

	# Extremos del borde donde se abre sobre la mesa (mismos tramos que kitchen_road.gd).
	var segment: float = track.length() / _track.segment_count()
	var gap: float = Road.gap_start(track)
	var caps := PackedVector3Array()
	for end: Array in [[ceilf(gap / segment - 0.5) * segment, 1.0],
			[ceilf((gap + Road.GAP_LENGTH) / segment - 0.5) * segment, -1.0]]:
		var offset: float = end[0]
		var profile: Array[Vector3] = []
		for point: Vector2 in [Vector2(0.0, 0.0), Vector2(0.0, Road.RIM_HEIGHT - 0.3),
				Vector2(0.25, Road.RIM_HEIGHT), Vector2(Road.RIM_WIDTH, Road.RIM_HEIGHT),
				Vector2(Road.RIM_WIDTH, -0.1)]:
			profile.append(_track.at(offset, Road.HALF_WIDTH + point.x, point.y))
		var facing: Vector3 = track.direction_at(offset) * (end[1] as float)
		for index: int in range(1, profile.size() - 1):
			var b: Vector3 = profile[index]
			var c: Vector3 = profile[index + 1]
			if (profile[0] - c).cross(profile[0] - b).dot(facing) < 0.0:
				var swap: Vector3 = b
				b = c
				c = swap
			caps.append_array(PackedVector3Array([profile[0], b, c]))
	_track.add_faces(caps, Colors.WOOD_LIGHT).set_meta(KEEP_WINDING, true)


# Del piso y las migas se encargan _add_floor y _add_dressing: solo quedan los azulejos.
func _convert_multimesh(instance: MultiMeshInstance3D) -> void:
	var multi: MultiMesh = instance.multimesh
	var box := multi.mesh as BoxMesh
	if box == null or not is_equal_approx(box.size.z, 0.4):
		return
	for index: int in multi.instance_count:
		var placement: Transform3D = multi.get_instance_transform(index)
		_add_piece(_box_arrays(box.size), placement, "ceramic",
				multi.get_instance_color(index), false, TEXEL_REST, box.size)


func _convert_mesh(instance: MeshInstance3D, baked: Node3D) -> void:
	var override := instance.material_override as StandardMaterial3D
	if override != null:
		_add_unbaked(baked, instance, override, "Ventana")
		return
	var shadow: bool = instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if instance.mesh is ArrayMesh:
		_convert_faces(instance)
		return
	var primitive := instance.mesh as PrimitiveMesh
	var color: Color = (primitive.material as StandardMaterial3D).albedo_color
	var arrays: Array = []
	var size := Vector3.ONE
	if primitive is BoxMesh:
		size = (primitive as BoxMesh).size
		# La base bajo las baldosas no se ve: la reemplaza el piso.
		if color.is_equal_approx(Colors.GROUT):
			return
		arrays = _box_arrays(size)
	elif primitive is CylinderMesh:
		var cylinder := primitive as CylinderMesh
		var wide: float = 2.0 * maxf(cylinder.bottom_radius, cylinder.top_radius)
		size = Vector3(wide, cylinder.height, wide)
		arrays = _cylinder_arrays(cylinder)
	else:
		arrays = primitive.get_mesh_arrays()
		size = primitive.get_aabb().size
	if color.a < 1.0:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = color
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.05
		var mesh: ArrayMesh = _array_mesh(arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.transform = instance.transform
		_add_unbaked(baked, node, glass, "Vidrio")
		node.free()
		return
	var family: String = _family(color)
	if primitive is BoxMesh and color.is_equal_approx(Colors.CREAM) and size.y < 0.1 \
			and size.x > 100.0:
		family = "cloth"
	var texel: float = _texel(instance.position, size)
	if color.to_html(false) == "cfc8ba":
		texel = TEXEL_WALL
	_add_piece(arrays, instance.transform, family, color, shadow, texel, size)


func _add_unbaked(baked: Node3D, source: MeshInstance3D, material: StandardMaterial3D,
		label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = source.mesh.duplicate()
	node.transform = source.transform
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	baked.add_child(node, true)


func _family(color: Color) -> String:
	var hex: String = color.to_html(false)
	for family: String in FAMILY_COLORS:
		if FAMILY_COLORS[family].has(hex):
			return family
	return "painted"


func _texel(center: Vector3, size: Vector3) -> float:
	var near: bool = START_SECTOR.grow(maxf(size.x, size.z) * 0.5).has_point(
			Vector2(center.x, center.z))
	# Las piezas muy grandes (paredes, mesa) no suben de densidad por rozar el sector.
	return TEXEL_START if near and maxf(size.x, size.z) < 60.0 and center.y < 40.0 else TEXEL_REST


# Coloca una pieza, con UV por proyección de caja: la veta (U) sigue el lado mayor.
func _add_piece(arrays: Array, placement: Transform3D, family: String, color: Color,
		shadow: bool, texel: float, size: Vector3) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var units: float = FAMILIES[family]["units"]
	var shift := Vector2(_random.randf(), _random.randf())
	var longest: int = size.max_axis_index()
	var uvs := PackedVector2Array()
	var moved := PackedVector3Array()
	var turned := PackedVector3Array()
	for index: int in vertices.size():
		var point: Vector3 = vertices[index]
		var axis: int = normals[index].abs().max_axis_index()
		var u_axis: int = (axis + 1) % 3
		var v_axis: int = (axis + 2) % 3
		if v_axis == longest or (u_axis != longest and size[v_axis] > size[u_axis]):
			var swap: int = u_axis
			u_axis = v_axis
			v_axis = swap
		uvs.append(Vector2(point[u_axis], point[v_axis]) / units + shift)
		moved.append(placement * point)
		turned.append((placement.basis * normals[index]).normalized())
	_append(family, shadow, texel, placement.origin, moved, turned, uvs, color,
			arrays[Mesh.ARRAY_INDEX])


func _append(family: String, shadow: bool, texel: float, center: Vector3,
		vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array,
		color: Color, indices: PackedInt32Array) -> void:
	var key: String = "%s_%d_%d_%d_%d" % [family, int(shadow), roundi(texel * 10.0),
			floori(center.x / CHUNK), floori(center.z / CHUNK)]
	if not _blocks.has(key):
		var created := Block.new()
		created.family = family
		created.shadow = shadow
		created.texel = texel
		_blocks[key] = created
	var block: Block = _blocks[key]
	var base: int = block.vertices.size()
	block.vertices.append_array(vertices)
	block.normals.append_array(normals)
	block.uvs.append_array(uvs)
	var tint := PackedColorArray()
	tint.resize(vertices.size())
	tint.fill(Color(color, 1.0))
	block.colors.append_array(tint)
	for index: int in indices:
		block.indices.append(base + index)


# Calzada, bordes, rampa y marcas: normales hacia afuera del sólido, suavizadas, y UV a
# lo largo de la pista.
func _convert_faces(instance: MeshInstance3D) -> void:
	var material := instance.mesh.surface_get_material(0) as StandardMaterial3D
	var color: Color = material.albedo_color
	var family: String = "cloth" if CLOTH_ROADS.has(color.to_html(false)) else _family(color)
	var faces: PackedVector3Array = instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var track: TrackDefinition = _track.definition
	var length: float = track.length()
	var units: float = FAMILIES[family]["units"]
	# Triángulos por bloque: la pista cruza toda la habitación.
	var cells: Dictionary[Vector3i, PackedInt32Array] = {}
	var normals: PackedVector3Array = PackedVector3Array()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var smooth: Dictionary[Vector3i, Array] = {}
	faces = _without_stick_rim(faces, color)
	for first: int in range(0, faces.size(), 3):
		var a: Vector3 = faces[first]
		var b: Vector3 = faces[first + 1]
		var c: Vector3 = faces[first + 2]
		var middle: Vector3 = (a + b + c) / 3.0
		var normal: Vector3 = (a - c).cross(a - b).normalized()
		var offset: float = track.closest_offset(middle)
		if not instance.has_meta(KEEP_WINDING) \
				and normal.dot(_outward(track, middle, normal, offset)) < 0.0:
			var swap: Vector3 = faces[first + 1]
			faces[first + 1] = faces[first + 2]
			faces[first + 2] = swap
			normal = -normal
		normals.append(normal)
		offsets.append(offset)
		var near: bool = START_SECTOR.has_point(Vector2(middle.x, middle.z)) and middle.y < 5.0
		var cell := Vector3i(floori(middle.x / CHUNK), floori(middle.z / CHUNK), int(near))
		if not cells.has(cell):
			cells[cell] = PackedInt32Array()
		cells[cell].append(first)
		for corner: int in 3:
			var at_point := Vector3i((faces[first + corner] * 100.0).round())
			if not smooth.has(at_point):
				smooth[at_point] = []
			smooth[at_point].append(normal)
	var limit: float = cos(deg_to_rad(SMOOTH_ANGLE))
	for cell: Vector3i in cells:
		var vertices := PackedVector3Array()
		var shaded := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		var known: Dictionary = {}
		var center := Vector3((cell.x + 0.5) * CHUNK, 0.0, (cell.y + 0.5) * CHUNK)
		for first: int in cells[cell]:
			var face_normal: Vector3 = normals[first / 3]
			for corner: int in 3:
				var point: Vector3 = faces[first + corner]
				var sum := Vector3.ZERO
				for other: Vector3 in smooth[Vector3i((point * 100.0).round())]:
					if other.dot(face_normal) > limit:
						sum += other
				var along: float = track.closest_offset(point)
				if along - offsets[first / 3] > length * 0.5:
					along -= length
				elif offsets[first / 3] - along > length * 0.5:
					along += length
				var relative: Vector3 = point - track.point_at(along)
				var across: float = relative.dot(track.side_at(along))
				if absf(face_normal.y) < 0.5:
					across = relative.y
				var vertex: Array = [point, sum.normalized(), Vector2(along, across) / units]
				if not known.has(vertex):
					known[vertex] = vertices.size()
					vertices.append(point)
					shaded.append(vertex[1])
					uvs.append(vertex[2])
				indices.append(known[vertex])
		_append(family, true, TEXEL_START if cell.z == 1 else TEXEL_REST, center, vertices,
				shaded, uvs, color, indices)


# Quita el borde que reemplazan los listones.
func _without_stick_rim(faces: PackedVector3Array, color: Color) -> PackedVector3Array:
	if not Dressing.STICK_COLORS.has(color):
		return faces
	var track: TrackDefinition = _track.definition
	var kept := PackedVector3Array()
	for first: int in range(0, faces.size(), 3):
		var middle: Vector3 = (faces[first] + faces[first + 1] + faces[first + 2]) / 3.0
		var offset: float = track.closest_offset(middle)
		if middle.y > 3.0 or not Dressing.has_sticks(track, offset):
			kept.append_array(faces.slice(first, first + 3))
	return kept


func _outward(track: TrackDefinition, middle: Vector3, normal: Vector3,
		offset: float) -> Vector3:
	var relative: Vector3 = middle - track.point_at(offset)
	if absf(normal.y) >= 0.5:
		return Vector3.DOWN if relative.y < -0.3 else Vector3.UP
	var forward: Vector3 = track.direction_at(offset)
	# Frente de la rampa: mira hacia adelante.
	if absf(normal.dot(forward)) > 0.7:
		return forward
	var side: Vector3 = track.side_at(offset) * signf(relative.dot(track.side_at(offset)))
	var inner_rim: bool = relative.y >= 0.0 \
			and absf(relative.dot(track.side_at(offset))) < Road.HALF_WIDTH + 0.3
	return -side if inner_rim else side


# Caja con cantos biselados en 2 tramos: cada cara aporta la mitad de cada canto.
func _box_arrays(size: Vector3) -> Array:
	var half: Vector3 = size * 0.5
	var bevel: float = minf(BEVEL, BEVEL_RATIO * size[size.min_axis_index()])
	var inner: Vector3 = half - Vector3.ONE * bevel
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for axis: int in 3:
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var base: int = vertices.size()
			var us: Array[float] = [-inner[u] - bevel, -inner[u], inner[u], inner[u] + bevel]
			var vs: Array[float] = [-inner[v] - bevel, -inner[v], inner[v], inner[v] + bevel]
			for row: float in vs:
				for column: float in us:
					var point := Vector3.ZERO
					point[axis] = side * half[axis]
					point[u] = column
					point[v] = row
					var core: Vector3 = point.clamp(-inner, inner)
					var normal: Vector3 = (point - core).normalized()
					vertices.append(core + normal * bevel)
					normals.append(normal)
			for row: int in 3:
				for column: int in 3:
					var a: int = base + row * 4 + column
					# Godot toma como frente el sentido horario.
					if side > 0.0:
						indices.append_array(PackedInt32Array([a, a + 4, a + 1, a + 1, a + 4, a + 5]))
					else:
						indices.append_array(PackedInt32Array([a, a + 1, a + 4, a + 1, a + 5, a + 4]))
	return _arrays(vertices, normals, indices)


# Torneado de un perfil (radio, altura) con los dos cantos biselados.
func _cylinder_arrays(mesh: CylinderMesh) -> Array:
	var low: float = -mesh.height * 0.5
	var high: float = mesh.height * 0.5
	var bottom: float = mesh.bottom_radius
	var top: float = mesh.top_radius
	var bevel: float = minf(BEVEL,
			BEVEL_RATIO * minf(mesh.height, 2.0 * minf(bottom, top)))
	var side: Vector2 = Vector2(top - bottom, mesh.height).normalized()
	var out := Vector2(side.y, -side.x)
	var profile: Array[Vector2] = [Vector2(0.0, low)]
	var facing: Array[Vector2] = [Vector2(0.0, -1.0)]
	for end: Array in [[Vector2(bottom, low), Vector2(0.0, -1.0), Vector2(-bevel, 0.0),
			side * bevel, true], [Vector2(top, high), Vector2(0.0, 1.0), -side * bevel,
			Vector2(-bevel, 0.0), false]]:
		var corner: Vector2 = end[0]
		var flat: Vector2 = end[1]
		var from: Vector2 = corner + (end[2] as Vector2)
		var to: Vector2 = corner + (end[3] as Vector2)
		var lower: bool = end[4]
		profile.append_array([from, from * 0.25 + corner * 0.5 + to * 0.25, to])
		facing.append_array([flat if lower else out, (flat + out).normalized(),
				out if lower else flat])
	profile.append(Vector2(0.0, high))
	facing.append(Vector2(0.0, 1.0))
	var segments: int = maxi(28, mesh.radial_segments)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for step: int in segments + 1:
		var angle: float = TAU * step / segments
		var radial := Vector3(sin(angle), 0.0, cos(angle))
		for index: int in profile.size():
			vertices.append(radial * profile[index].x + Vector3.UP * profile[index].y)
			normals.append((radial * facing[index].x + Vector3.UP * facing[index].y).normalized())
	var count: int = profile.size()
	for step: int in segments:
		for index: int in count - 1:
			var a: int = step * count + index
			var b: int = a + count
			if index > 0:
				indices.append_array(PackedInt32Array([a, a + 1, b]))
			if index < count - 2:
				indices.append_array(PackedInt32Array([b, a + 1, b + 1]))
	return _arrays(vertices, normals, indices)


static func _arrays(vertices: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _array_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# Piso: un plano de baldosas en vez de cientos sueltas, partido en el sector de salida.
func _add_floor(baked: Node3D) -> void:
	var west: float = Room.WEST
	var east: float = Room.EAST
	var north: float = Room.NORTH
	var south: float = Room.SOUTH
	var start: Rect2 = START_SECTOR.intersection(Rect2(west, north, east - west, south - north))
	var parts: Array[Rect2] = [
		start,
		Rect2(west, north, east - west, start.position.y - north),
		Rect2(west, start.position.y, start.position.x - west, start.size.y),
		Rect2(start.end.x, start.position.y, east - start.end.x, start.size.y),
	]
	for index: int in parts.size():
		var part: Rect2 = parts[index]
		var texel: float = TEXEL_START if index == 0 else TEXEL_REST
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		var colors := PackedColorArray()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var point: Vector2 = part.position + part.size * corner
			vertices.append(Vector3(point.x, -0.06, point.y))
			normals.append(Vector3.UP)
			uvs.append((point - Vector2(west, north)) / FAMILIES["floor"]["units"])
			uv2s.append(Vector2.ONE / (part.size / texel) + corner
					* (Vector2.ONE - 2.0 * Vector2.ONE / (part.size / texel)))
			colors.append(Color.WHITE)
		var arrays: Array = _arrays(vertices, normals, PackedInt32Array([0, 1, 2, 0, 2, 3]))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh: ArrayMesh = _with_tangents(arrays)
		mesh.lightmap_size_hint = Vector2i((part.size / texel).ceil())
		_add_instance(baked, mesh, "floor", "piso_%d" % index, true)


static func _with_tangents(arrays: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from(_array_mesh(arrays), 0)
	tool.generate_tangents()
	return tool.commit()


func _save_blocks(baked: Node3D) -> void:
	var keys: Array = _blocks.keys()
	keys.sort()
	for key: String in keys:
		var block: Block = _blocks[key]
		var arrays: Array = _arrays(block.vertices, block.normals, block.indices)
		arrays[Mesh.ARRAY_TEX_UV] = block.uvs
		arrays[Mesh.ARRAY_COLOR] = block.colors
		var mesh: ArrayMesh = _with_tangents(arrays)
		var error: Error = mesh.lightmap_unwrap(Transform3D.IDENTITY, block.texel)
		if error != OK:
			printerr("Sin UV2 para %s: %s" % [key, error_string(error)])
		_add_instance(baked, mesh, block.family, key.replace("-", "m"), block.shadow)


func _add_instance(baked: Node3D, mesh: ArrayMesh, family: String, label: String,
		shadow: bool) -> void:
	mesh.surface_set_material(0, _material(family))
	var path: String = MESH_DIR.path_join(label + ".res")
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	mesh.take_over_path(path)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baked.add_child(node)


# Un material por familia: el color de la paleta va en los vértices.
func _material(family: String) -> StandardMaterial3D:
	if _materials.has(family):
		return _materials[family]
	var data: Dictionary = FAMILIES[family]
	var material := StandardMaterial3D.new()
	material.resource_name = family
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = data["roughness"]
	material.metallic = data["metallic"]
	material.clearcoat_enabled = data["clearcoat"] > 0.0
	material.clearcoat = data["clearcoat"]
	material.clearcoat_roughness = 0.2
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# La calzada son láminas: se ven de ambos lados.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var albedo: Texture2D = _texture(family, "albedo")
	if albedo != null:
		material.albedo_texture = albedo
		# Salvo el piso, las texturas son neutras: se compensa su media.
		if family != "floor":
			var gain: float = 1.0 / maxf(_mean(albedo), 0.5)
			material.albedo_color = Color(gain, gain, gain).linear_to_srgb()
	var orm: Texture2D = _texture(family, "orm")
	if orm != null:
		material.ao_enabled = true
		material.ao_texture = orm
		material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.roughness = 1.0
		material.roughness_texture = orm
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if data["metallic"] > 0.0:
			material.metallic_texture = orm
			material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	var normal: Texture2D = _texture(family, "normal")
	if normal != null:
		material.normal_enabled = true
		material.normal_texture = normal
	_materials[family] = material
	return material


static func _texture(family: String, map: String) -> Texture2D:
	var path: String = TEXTURE_PATH % [family, map]
	if not ResourceLoader.exists(path):
		print("Falta la textura %s" % path)
		return null
	return load(path) as Texture2D


# Media lineal de una textura neutra.
static func _mean(texture: Texture2D) -> float:
	var image: Image = texture.get_image()
	image.decompress()
	image.convert(Image.FORMAT_RGB8)
	image.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var total: float = 0.0
	for y: int in 64:
		for x: int in 64:
			total += image.get_pixel(x, y).srgb_to_linear().get_luminance()
	return total / 4096.0


# Luces, ambiente, sondas y LightmapGI: quedan en la escena, con el mismo ajuste horneado.
func _add_light_nodes(baked: Node3D) -> void:
	var lights := Node3D.new()
	_track.add_lights(lights)
	for light: Node in lights.get_children():
		lights.remove_child(light)
		baked.add_child(light, true)
	lights.free()

	var lightmap := LightmapGI.new()
	lightmap.name = "LightmapGI"
	lightmap.quality = LightmapGI.BAKE_QUALITY_HIGH
	lightmap.bounces = 3
	lightmap.directional = true
	lightmap.use_denoiser = true
	lightmap.interior = false
	lightmap.max_texture_size = 4096
	lightmap.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
	lightmap.environment_custom_color = Color(0.8, 0.8, 0.84)
	lightmap.environment_custom_energy = 2.2
	lightmap.bounce_indirect_energy = 2.0
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
	baked.add_child(lightmap)

	# Sondas a lo largo de la pista, a la altura de autos y aviones.
	var track: TrackDefinition = _track.definition
	var offset: float = 0.0
	while offset < track.length():
		for height: float in [1.5, 8.0]:
			var probe := LightmapProbe.new()
			probe.position = track.point_at(offset) + Vector3.UP * height
			baked.add_child(probe, true)
		offset += 20.0

	for x: float in [-70.0, 80.0]:
		var reflection := ReflectionProbe.new()
		reflection.position = Vector3(x, 14.0, 108.0)
		reflection.size = Vector3(160.0, 32.0, 70.0)
		reflection.box_projection = true
		reflection.update_mode = ReflectionProbe.UPDATE_ONCE
		reflection.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		baked.add_child(reflection, true)
