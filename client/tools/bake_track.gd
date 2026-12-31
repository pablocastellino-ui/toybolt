extends SceneTree
## Genera la escena visual de la Cocina (sin colisiones ni scripts) lista para hornear la luz.
## Uso: godot --path client --script res://tools/bake_track.gd [-- --track=kitchen_2]
## (con ventana: lee mallas y texturas de la GPU). El horneado lo hace addons/bake_track; ver
## tools/bake_track.ps1.

const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Props: GDScript = preload("res://content/tracks/kitchen/kitchen_props.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")
const ThemeProbes: GDScript = preload("res://tools/theme_probes.gd")
const Dressing: GDScript = preload("res://tools/kitchen_dressing.gd")
const Ceiling: GDScript = preload("res://tools/kitchen_ceiling.gd")
const Probes: GDScript = preload("res://tools/kitchen_probes.gd")
const ReflectionProbes: GDScript = preload("res://tools/reflection_probes.gd")

const MESH_DIR: String = "res://content/tracks/kitchen/kitchen_baked_meshes"
const TEXTURE_PATH: String = "res://assets/kitchen/textures/%s_%s.png"

## Familias de material: unidades que cubre la textura, rugosidad, metálico y barniz.
const FAMILIES: Dictionary[String, Dictionary] = {
	"floor": {"units": 48.0, "roughness": 0.35, "metallic": 0.0, "clearcoat": 0.0},
	"wood": {"units": 24.0, "roughness": 0.45, "metallic": 0.0, "clearcoat": 0.2,
			"clearcoat_roughness": 0.5},
	"paper": {"units": 16.0, "roughness": 0.9, "metallic": 0.0, "clearcoat": 0.0},
	"steel": {"units": 16.0, "roughness": 0.35, "metallic": 1.0, "clearcoat": 0.0},
	"plaster": {"units": 32.0, "roughness": 0.95, "metallic": 0.0, "clearcoat": 0.0},
	"ceramic": {"units": 24.0, "roughness": 0.2, "metallic": 0.0, "clearcoat": 0.3},
	"stone": {"units": 24.0, "roughness": 0.55, "metallic": 0.0, "clearcoat": 0.0},
	"cloth": {"units": 8.0, "roughness": 0.95, "metallic": 0.0, "clearcoat": 0.0},
	"painted": {"units": 24.0, "roughness": 0.6, "metallic": 0.0, "clearcoat": 0.0},
	"plastic": {"units": 16.0, "roughness": 0.35, "metallic": 0.0, "clearcoat": 0.25},
	"water": {"units": 24.0, "roughness": 0.06, "metallic": 0.0, "clearcoat": 0.0},
}
## Barniz de las familias que no indican otro. En la madera, el sol dejaba una mancha blanca.
const CLEARCOAT_ROUGHNESS: float = 0.2
## Las baldosas claras al sol se quemaban.
const FLOOR_ALBEDO: float = 0.8
## Relleno horneado bajo la mesa: posiciones en planta, altura y valores.
const UNDER_TABLE_X: Array[float] = [-240.0, -170.0, -100.0, -30.0, 40.0, 95.0]
const UNDER_TABLE_Z: Array[float] = [80.0, 175.0]
const UNDER_TABLE_HEIGHT: float = 22.0
const UNDER_TABLE_RANGE: float = 80.0
const UNDER_TABLE_ENERGY: float = 1.8
## Colores (hex sin #) de cada familia; los que no figuran son "painted".
const FAMILY_COLORS: Dictionary[String, Array] = {
	"wood": ["b98a5e", "8c6b4e", "d2b48c", "ad8057"],
	"steel": ["a3a8ab", "5f656a", "8d9498", "868d91", "c5c8ca"],
	"ceramic": ["f1eee6", "a9bcc9"],
	"paper": ["b39670", "8f7759", "938a7e", "8b8276", "a88c68"],
	"plaster": ["cfc8ba"],
	"stone": ["9c9890", "99969c", "928f95"],
}
## Calzada de repasador: solo en mallas de triángulos.
const CLOTH_ROADS: Array[String] = ["8e9c86", "c9cbb8"]

## Unidades por téxel del mapa de luz.
const TEXEL_START: float = 0.4
const TEXEL_REST: float = 1.2
const TEXEL_WALL: float = 3.0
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
	## Rampas de un salto con agua: nunca se quitan del reflejo.
	var dry: bool = false
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()


var _track: Kitchen
var _id: String = "kitchen"
## Sector de salida, en planta.
var _start_sector: Rect2
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _blocks: Dictionary[String, Block] = {}
var _materials: Dictionary[String, StandardMaterial3D] = {}
## Huellas del agua: paso al espacio de la lámina, rectángulo en planta y altura.
var _water: Array[Dictionary] = []


func _initialize() -> void:
	await process_frame
	_random.seed = 5
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track="):
			_id = argument.trim_prefix("--track=")
	if TrackRegistry.environment(_id) != "kitchen" or not (TrackRegistry.has(_id) or TrackRegistry.is_arena(_id)):
		printerr("Uso: [-- --track=ID de un recorrido de la Cocina]")
		quit(2)
		return
	_track = TrackRegistry.scene(_id).instantiate() as Kitchen
	root.add_child(_track)
	_track.build()
	_track.definition.prepare()
	_start_sector = _track.layout["start_sector"]
	_add_caps()
	var baked := Node3D.new()
	baked.name = "KitchenBaked"
	root.add_child(baked)
	if _has_mesh_dir():
		_prepare_mesh_dir()
	_convert_geometry(baked)
	var props: Dictionary[String, Mesh] = Dressing.load_meshes()
	_add_models(baked)
	_add_floor(baked)
	_add_arena_ramps()
	_save_blocks(baked)
	_add_dressing(baked, props)
	Ceiling.add(baked)
	_add_light_nodes(baked)
	ReflectionProbes.add(baked, Probes.boxes())
	var packed := PackedScene.new()
	_own(baked, baked)
	var error: Error = packed.pack(baked)
	if error == OK:
		error = ResourceSaver.save(packed, Kitchen.baked_path(_id),
				ResourceSaver.FLAG_NONE if _has_mesh_dir() else ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr("No se pudo guardar la escena: %s" % error_string(error))
	print("Escena generada: %d bloques" % _blocks.size())
	quit(0 if error == OK else 1)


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
		_store(mesh, "objeto_%s" % label.to_lower())
		props[label] = mesh
	Dressing.add_loose(baked, props, _track.definition)
	Dressing.add_crumbs(baked, props, _start_sector.grow(6.0), 80, 23, _track.definition)
	Dressing.add_crumbs(baked, props, Rect2(Room.WEST + 10.0, -130.0, 560.0, 270.0), 90, 24,
			_track.definition)


func _own(node: Node, owner_node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)


# Los otros recorridos llevan las mallas dentro de la escena, como las pistas temáticas.
func _has_mesh_dir() -> bool:
	return _id == "kitchen"


func _store(mesh: Mesh, label: String) -> void:
	if not _has_mesh_dir():
		return
	var path: String = MESH_DIR.path_join(label + ".res")
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	mesh.take_over_path(path)


func _prepare_mesh_dir() -> void:
	DirAccess.make_dir_recursive_absolute(MESH_DIR)
	for file: String in DirAccess.get_files_at(MESH_DIR):
		DirAccess.remove_absolute(MESH_DIR.path_join(file))


func _convert_geometry(baked: Node3D) -> void:
	for child: Node in _track.get_children():
		if child.has_meta(Kitchen.MODELED):
			continue
		if child is MultiMeshInstance3D:
			_convert_multimesh(child)
		elif child is MeshInstance3D:
			_convert_mesh(child, baked)


# Rampas de la arena (RF-102): madera, con los costados cerrados.
func _add_arena_ramps() -> void:
	var units: float = FAMILIES["wood"]["units"]
	for ramp: Dictionary in _track.arena_data.get("ramps", []):
		for face: Dictionary in ArenaRamps.faces(ramp):
			var corners: Array[Vector3] = face["points"]
			var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]) \
					.normalized()
			var color: Color = Colors.CARDBOARD_DARK
			if face["top"]:
				color = Color("b98a5e") if int(face["piece"]) % 2 == 0 else Color("ad8057")
			var uvs := PackedVector2Array()
			for uv: Vector2 in face["uv"]:
				uvs.append(uv / units)
			_append("wood", true, TEXEL_REST, (corners[0] + corners[2]) * 0.5,
					PackedVector3Array(corners), PackedVector3Array([normal, normal, normal, normal]),
					uvs, color, PackedInt32Array([0, 1, 2, 0, 2, 3]))


# Las rampas son huecas: por dentro el mapa de luz queda negro. Los costados se cierran en
# lo visual, con las caras ya orientadas hacia afuera.
func _add_caps() -> void:
	var sides := PackedVector3Array()
	for ramp: Dictionary in _track.ramps():
		if ramp.has("gap"):
			continue
		var start: float = Road.ramp_start(_track.definition, ramp)
		var step: float = float(ramp["length"]) / 7.0
		for index: int in 7:
			var from: float = start + index * step
			var low: float = float(ramp["height"]) * index / 7.0
			var high: float = float(ramp["height"]) * (index + 1) / 7.0
			for side: float in [-1.0, 1.0]:
				var lateral: float = float(ramp["lateral"]) \
						+ side * (float(ramp["half"]) - 0.01)
				var a: Vector3 = _track.at(from, lateral, 0.0)
				var b: Vector3 = _track.at(from + step, lateral, 0.0)
				var c: Vector3 = _track.at(from + step, lateral, high)
				var d: Vector3 = _track.at(from, lateral, low)
				if side > 0.0:
					Kitchen.add_quad(sides, a, d, c, b)
				else:
					Kitchen.add_quad(sides, a, b, c, d)
	if not sides.is_empty():
		_track.add_faces(sides, Colors.CARDBOARD_DARK).set_meta(KEEP_WINDING, true)


# Saltos y objetos grandes, de art/kitchen/build_jumps.py: se funden con los bloques. Cada
# material lleva el nombre de su familia; las UV vienen en unidades y el color por vértice.
func _add_models(baked: Node3D) -> void:
	var models: Dictionary[String, Mesh] = Dressing.load_meshes(Dressing.MODELS)
	for ramp: Dictionary in _track.ramps():
		if not ramp.has("gap"):
			continue
		var start: float = Road.ramp_start(_track.definition, ramp)
		var forward: Vector3 = _track.definition.direction_at(start)
		var side: Vector3 = _track.definition.side_at(start)
		var placement := Transform3D(
				Basis(forward, side.cross(forward), side), _track.at(start, 0.0, 0.0))
		var water: String = "ReflectionPlane_%s" % ramp["model"]
		var basin: String = "WaterBasin_%s" % ramp["model"]
		_add_model(models["jump_%s" % ramp["model"]], placement, models.has(water))
		if models.has(water):
			_add_water(baked, models[water], placement, water)
		if models.has(basin):
			_add_basin(baked, models[basin], placement, basin)
	for data: Array in Props.GIANTS:
		if not Props.giant_fits(_track.definition, data):
			continue
		_add_model(models["big_%s" % data[0]],
				Transform3D(Basis(Vector3.UP, data[2]), data[1]))


func _add_model(mesh: Mesh, placement: Transform3D, dry: bool = false) -> void:
	for surface: int in mesh.get_surface_count():
		var family: String = mesh.surface_get_material(surface).resource_name
		if not FAMILIES.has(family):
			printerr("Familia desconocida: %s" % family)
			continue
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for index: int in count:
			vertices.append(placement * (arrays[Mesh.ARRAY_VERTEX][index] as Vector3))
			normals.append(placement.basis * (arrays[Mesh.ARRAY_NORMAL][index] as Vector3))
			uvs.append(arrays[Mesh.ARRAY_TEX_UV][index] / float(FAMILIES[family]["units"]))
			# Blender lo escribe en lineal y el material de la familia lo espera en sRGB.
			colors.append((arrays[Mesh.ARRAY_COLOR][index] as Color).linear_to_srgb())
		_append(family, true, TEXEL_REST, placement.origin, vertices, normals, uvs, Color.WHITE,
				arrays[Mesh.ARRAY_INDEX], colors, dry)


# Lámina de agua: nodo propio sin sombra ni luz horneada; su material lo pone el fixer.
func _add_water(baked: Node3D, mesh: Mesh, placement: Transform3D, label: String) -> void:
	var box: AABB = mesh.get_aabb()
	_water.append({
		"inverse": placement.affine_inverse(),
		"area": Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(1.0),
		"height": box.end.y,
	})
	var node: MeshInstance3D = _model_node(mesh, placement, label)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	baked.add_child(node)


# La fuente: horneada, con su UV2 y el material de familia de cada superficie.
func _add_basin(baked: Node3D, mesh: Mesh, placement: Transform3D, label: String) -> void:
	var node: MeshInstance3D = _model_node(mesh, placement, label)
	var error: Error = (node.mesh as ArrayMesh).lightmap_unwrap(placement, TEXEL_REST)
	if error != OK:
		printerr("Sin UV2 para %s: %s" % [label, error_string(error)])
	baked.add_child(node)


# Copia un modelo con las UV y colores que esperan los materiales de familia.
func _model_node(source: Mesh, placement: Transform3D, label: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for surface: int in source.get_surface_count():
		var family: String = source.surface_get_material(surface).resource_name
		if not FAMILIES.has(family):
			printerr("Familia desconocida: %s" % family)
			continue
		var arrays: Array = source.surface_get_arrays(surface)
		var uvs := PackedVector2Array()
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			uvs.append(uv / float(FAMILIES[family]["units"]))
		var colors := PackedColorArray()
		for color: Color in arrays[Mesh.ARRAY_COLOR]:
			colors.append(color.linear_to_srgb())
		var copy: Array = _arrays(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL],
				arrays[Mesh.ARRAY_INDEX])
		copy[Mesh.ARRAY_TEX_UV] = uvs
		copy[Mesh.ARRAY_COLOR] = colors
		var tool := SurfaceTool.new()
		tool.create_from(_array_mesh(copy), 0)
		tool.generate_tangents()
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(family))
	_store(mesh, label.to_lower())
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.transform = placement
	node.layers = Kitchen.NO_REFLECTION_LAYER
	return node


# Si algún triángulo queda bajo el agua y dentro de su huella en planta.
func _under_water(block: Block) -> bool:
	for water: Dictionary in _water:
		var inverse: Transform3D = water["inverse"]
		var area: Rect2 = water["area"]
		var height: float = water["height"]
		for first: int in range(0, block.indices.size(), 3):
			var a: Vector3 = inverse * block.vertices[block.indices[first]]
			var b: Vector3 = inverse * block.vertices[block.indices[first + 1]]
			var c: Vector3 = inverse * block.vertices[block.indices[first + 2]]
			if minf(a.y, minf(b.y, c.y)) >= height - 0.05:
				continue
			var bounds := Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)) \
					.expand(Vector2(c.x, c.z))
			if area.intersects(bounds, true):
				return true
	return false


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
	if color.is_equal_approx(Colors.LINEN):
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
	var near: bool = _start_sector.grow(maxf(size.x, size.z) * 0.5).has_point(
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
		color: Color, indices: PackedInt32Array,
		colors: PackedColorArray = PackedColorArray(), dry: bool = false) -> void:
	var key: String = "%s_%d_%d_%d_%d" % [family, int(shadow), roundi(texel * 10.0),
			floori(center.x / CHUNK), floori(center.z / CHUNK)]
	if dry:
		key += "_rampa"
	if not _blocks.has(key):
		var created := Block.new()
		created.family = family
		created.shadow = shadow
		created.texel = texel
		created.dry = dry
		_blocks[key] = created
	var block: Block = _blocks[key]
	var base: int = block.vertices.size()
	block.vertices.append_array(vertices)
	block.normals.append_array(normals)
	block.uvs.append_array(uvs)
	var tint: PackedColorArray = colors
	if tint.is_empty():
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
	var units: float = FAMILIES.get(family, FAMILIES["painted"])["units"]
	# Triángulos por bloque: la pista cruza toda la habitación.
	var cells: Dictionary[Vector3i, PackedInt32Array] = {}
	var normals: PackedVector3Array = PackedVector3Array()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var smooth: Dictionary[Vector3i, Array] = {}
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
		var near: bool = _start_sector.has_point(Vector2(middle.x, middle.z)) and middle.y < 5.0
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
				var uv := Vector2(along, across)
				if absf(face_normal.y) < 0.5:
					# El final de la rampa cruza la pista: a lo largo no tiene extensión, y una UV
					# degenerada da tangentes inválidas (se ve negro).
					var crossing: bool = absf(face_normal.dot(track.direction_at(along))) > 0.7
					uv = Vector2(across if crossing else along, relative.y)
				var vertex: Array = [point, sum.normalized(), uv / units]
				if not known.has(vertex):
					known[vertex] = vertices.size()
					vertices.append(point)
					shaded.append(vertex[1])
					uvs.append(vertex[2])
				indices.append(known[vertex])
		_append(family, true, TEXEL_START if cell.z == 1 else TEXEL_REST, center, vertices,
				shaded, uvs, color, indices)


func _outward(track: TrackDefinition, middle: Vector3, normal: Vector3,
		offset: float) -> Vector3:
	var relative: Vector3 = middle - track.point_at(offset)
	if absf(normal.y) >= 0.5:
		return Vector3.DOWN if relative.y < -0.3 else Vector3.UP
	var forward: Vector3 = track.direction_at(offset)
	# Frente de la rampa: mira hacia adelante.
	if absf(normal.dot(forward)) > 0.7:
		return forward
	return track.side_at(offset) * signf(relative.dot(track.side_at(offset)))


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
	var start: Rect2 = _start_sector.intersection(Rect2(west, north, east - west, south - north))
	var parts: Array[Rect2] = [
		start,
		Rect2(west, north, east - west, start.position.y - north),
		Rect2(west, start.position.y, start.position.x - west, start.size.y),
		Rect2(start.end.x, start.position.y, east - start.end.x, start.size.y),
		Rect2(west, start.end.y, east - west, south - start.end.y),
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
			vertices.append(Vector3(point.x, -Road.SURFACE_GAP, point.y))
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
		var node: MeshInstance3D = _add_instance(baked, mesh, block.family, key.replace("-", "m"),
				block.shadow)
		if not block.dry and _under_water(block):
			node.layers = Kitchen.NO_REFLECTION_LAYER


func _add_instance(baked: Node3D, mesh: ArrayMesh, family: String, label: String,
		shadow: bool) -> MeshInstance3D:
	mesh.surface_set_material(0, _material(family))
	_store(mesh, label)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	baked.add_child(node)
	return node


# Un material por familia: el color de la paleta va en los vértices.
func _material(family: String) -> StandardMaterial3D:
	if _materials.has(family):
		return _materials[family]
	var data: Dictionary = FAMILIES.get(family, FAMILIES["painted"])
	var material := StandardMaterial3D.new()
	material.resource_name = family
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = data["roughness"]
	material.metallic = data["metallic"]
	material.clearcoat_enabled = data["clearcoat"] > 0.0
	material.clearcoat = data["clearcoat"]
	material.clearcoat_roughness = data.get("clearcoat_roughness", CLEARCOAT_ROUGHNESS)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# La calzada son láminas: se ven de ambos lados.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var albedo: Texture2D = _texture(family, "albedo")
	if albedo != null:
		material.albedo_texture = albedo
		# Salvo el piso, las texturas son neutras: se compensa su media.
		if family == "floor":
			material.albedo_color = Color(FLOOR_ALBEDO, FLOOR_ALBEDO, FLOOR_ALBEDO)
		else:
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


# Rebote de la mañana bajo la mesa: sin él la calzada queda casi negra (RF-85). Solo se
# hornea para el escenario; los autos lo reciben igual.
func _add_under_table_lights(baked: Node3D) -> void:
	for x: float in UNDER_TABLE_X:
		for z: float in UNDER_TABLE_Z:
			var light := OmniLight3D.new()
			light.position = Vector3(x, UNDER_TABLE_HEIGHT, z)
			light.omni_range = UNDER_TABLE_RANGE
			light.omni_attenuation = 0.8
			light.light_color = Color(1.0, 0.92, 0.82)
			light.light_energy = UNDER_TABLE_ENERGY
			light.light_specular = 0.0
			light.light_bake_mode = Light3D.BAKE_STATIC
			baked.add_child(light, true)


# Luces, ambiente, sondas de luz y LightmapGI: quedan en la escena, con el mismo ajuste horneado.
func _add_light_nodes(baked: Node3D) -> void:
	var lights := Node3D.new()
	_track.add_lights(lights)
	for light: Node in lights.get_children():
		lights.remove_child(light)
		baked.add_child(light, true)
	lights.free()
	_add_under_table_lights(baked)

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
	lightmap.environment_custom_energy = 1.5
	lightmap.bounce_indirect_energy = 2.0
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
	baked.add_child(lightmap)

	# Sondas a lo largo de la pista, a la altura de autos y aviones.
	var track: TrackDefinition = _track.definition
	var offset: float = 0.0
	if track.is_arena():
		for spot: Vector3 in ThemeProbes.arena_points(track, _track.create_world()):
			var probe := LightmapProbe.new()
			probe.position = spot
			baked.add_child(probe, true)
	while not track.is_arena() and offset < track.length():
		for height: float in [1.5, 8.0]:
			var probe := LightmapProbe.new()
			probe.position = track.point_at(offset) + Vector3.UP * height
			baked.add_child(probe, true)
		offset += 20.0
