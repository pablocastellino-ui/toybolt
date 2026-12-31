extends SceneTree
## Genera la escena visual de una pista temática (sin colisiones ni scripts) lista para
## hornear la luz, a partir de sus datos y de su .glb. Las mallas quedan dentro de la escena,
## que se guarda en binario comprimido: pocos archivos por pista. Ver docs/flujo-escenarios.md.
## Uso: godot --path client --script res://tools/bake_theme.gd -- --track=ID (con ventana:
## lee mallas de la GPU). El horneado lo hace addons/bake_track; ver tools/bake_track.ps1.

const ThemedTrack: GDScript = preload("res://content/tracks/theme/themed_track.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const Materials: GDScript = preload("res://presentation/theme_materials.gd")
const ReflectionProbes: GDScript = preload("res://tools/reflection_probes.gd")
const ThemeProbes: GDScript = preload("res://tools/theme_probes.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")
const RoadClearance: GDScript = preload("res://tools/road_clearance.gd")

## Unidades por téxel del mapa de luz, por comienzo del nombre del modelo. El primero que
## coincide gana; "texel" en un objeto lo cambia.
const TEXELS: Array[Array] = [["bg_", 14.0], ["jump_", 1.8], ["platform_", 4.0],
		["support_", 2.0], ["big_", 3.2], ["", 3.2]]
const GROUND_TEXEL: float = 7.0
const DECK_TEXEL: float = 3.0
const GROUND_TILE: float = 115.0
## El piso visual va apenas bajo la colisión; las zonas, un poco más arriba.
const GROUND_Y: float = -0.14
const PATCH_Y: float = -0.08
const DECK_Y: float = -0.03
const DECK_DEPTH: float = 1.6
const DECK_CHUNK: float = 150.0
const SCATTER_CELL: float = 110.0
## Relleno horneado bajo los muebles por los que pasa la calzada: sin él queda casi negra.
const UNDER_SPACING: float = 60.0
const UNDER_RANGE: float = 80.0
## En las arenas van en grilla bajo todo el mueble.
const ARENA_UNDER_SPACING: float = 90.0
const UNDER_ENERGY: float = 2.2
## Al aire libre entra luz por los costados.
const UNDER_ENERGY_OUTDOORS: float = 1.2

var _track: ThemedTrack
var _data: Dictionary
var _materials: Materials = Materials.new()
var _sources: Dictionary = {}
var _meshes: Dictionary = {}
var _baked: Node3D
var _count: int = 0
var _noise: FastNoiseLite = FastNoiseLite.new()


## Geometría que se va juntando en una malla.
class Part:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()

	## Cuatro esquinas en sentido horario vistas de frente.
	func quad(corners: Array[Vector3], uv: Array[Vector2], color: Color) -> void:
		quad_colored(corners, uv, [color, color, color, color])

	func quad_colored(corners: Array[Vector3], uv: Array[Vector2], tones: Array[Color]) -> void:
		var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]) \
				.normalized()
		var base: int = vertices.size()
		for index: int in 4:
			vertices.append(corners[index])
			normals.append(normal)
			uvs.append(uv[index])
			colors.append(tones[index])
		for index: int in [0, 1, 2, 0, 2, 3]:
			indices.append(base + index)


func _initialize() -> void:
	await process_frame
	var id: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track="):
			id = argument.trim_prefix("--track=")
	if not (TrackRegistry.has(id) or TrackRegistry.is_arena(id)) or not FileAccess.file_exists(ThemedTrack.data_path(id)):
		printerr("Uso: -- --track=ID de una pista temática")
		quit(2)
		return
	_track = TrackRegistry.scene(id).instantiate() as ThemedTrack
	root.add_child(_track)
	_track.build()
	_track.definition.prepare()
	_data = _track.data
	_sources = _materials.load_meshes(ThemedTrack.model_path(id))
	_noise.seed = 5
	_noise.frequency = 0.012
	_baked = Node3D.new()
	_baked.name = "Baked"
	root.add_child(_baked)
	_add_ground()
	_add_patches()
	_add_decks()
	_add_ramps()
	_add_platforms_and_jumps()
	_add_supports()
	_add_objects()
	_add_rows()
	_add_scatter()
	_add_under_lights()
	_add_light_nodes()
	for node: Node in _baked.find_children("*", "", true, false):
		node.owner = _baked
	var packed := PackedScene.new()
	var error: Error = packed.pack(_baked)
	if error == OK:
		error = ResourceSaver.save(packed, ThemedTrack.baked_path(id),
				ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr("No se pudo guardar la escena: %s" % error_string(error))
	print("Escena generada: %d instancias, %d mallas" % [_count, _meshes.size()])
	quit(0 if error == OK else 1)


# Malla de un modelo, con su UV2 si va al mapa de luz (texel > 0). Se comparte entre copias.
func _mesh(model: String, texel: float) -> ArrayMesh:
	var key: String = "%s_%d" % [model, roundi(texel * 10.0)]
	if _meshes.has(key):
		return _meshes[key]
	if not _sources.has(model):
		printerr("Falta el modelo %s en el .glb" % model)
		return null
	var mesh: ArrayMesh = _materials.convert(_sources[model])
	if texel > 0.0:
		_unwrap(mesh, texel, key)
	_meshes[key] = mesh
	return mesh


func _unwrap(mesh: ArrayMesh, texel: float, label: String) -> void:
	var error: Error = mesh.lightmap_unwrap(Transform3D.IDENTITY, texel)
	if error != OK:
		printerr("Sin UV2 para %s: %s" % [label, error_string(error)])


static func _texel(model: String) -> float:
	for entry: Array in TEXELS:
		if model.begins_with(entry[0]):
			return entry[1]
	return 3.2


## probe: sin mapa de luz, toma la luz de las sondas (follaje y lo chico).
func _place(model: String, placement: Transform3D, probe: bool = false,
		texel: float = 0.0) -> MeshInstance3D:
	probe = probe or _is_foliage(model)
	var mesh: ArrayMesh = _mesh(model,
			0.0 if probe else (texel if texel > 0.0 else _texel(model)))
	if mesh == null:
		return null
	var node: MeshInstance3D = _add_instance(mesh, model, placement)
	if probe:
		node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	# El fondo está fuera del alcance de las sombras de los autos: no cuesta las cuatro.
	if model.begins_with("bg_") and model != "bg_house":
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# Si la mayor parte del modelo son tarjetas de hojas.
func _is_foliage(model: String) -> bool:
	var source: Mesh = _sources.get(model)
	if source == null:
		return false
	var leaves: int = 0
	var total: int = 0
	for surface: int in source.get_surface_count():
		var count: int = (source.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				as PackedVector3Array).size()
		total += count
		if source.surface_get_material(surface).resource_name == "foliage":
			leaves += count
	return leaves * 2 > total


func _add_instance(mesh: Mesh, label: String, placement: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	_count += 1
	node.name = "%s_%d" % [label, _count]
	node.mesh = mesh
	node.transform = placement
	_baked.add_child(node)
	return node


func _add_part(part: Part, family: String, label: String, texel: float) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	_materials.add_surface(mesh, family, part.vertices, part.normals, part.uvs, part.colors,
			part.indices)
	if texel > 0.0:
		_unwrap(mesh, texel, label)
	_meshes[label] = mesh
	return _add_instance(mesh, label, Transform3D.IDENTITY)


# Plano horizontal con la textura repetida cada `units`, sin costuras entre piezas.
func _flat(part: Part, rect: Rect2, y: float, color: Color, units: float) -> void:
	var corners: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for point: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]:
		corners.append(Vector3(point.x, y, point.y))
		uvs.append(point / units)
	part.quad(corners, uvs, color)


# Como _flat, en una grilla con el color variando de a poco: rompe la repetición.
func _lawn(part: Part, rect: Rect2, y: float, color: Color, units: float, step: float) -> void:
	var columns: int = maxi(1, ceili(rect.size.x / step))
	var rows: int = maxi(1, ceili(rect.size.y / step))
	var size := Vector2(rect.size.x / columns, rect.size.y / rows)
	for column: int in columns:
		for row: int in rows:
			var from: Vector2 = rect.position + size * Vector2(column, row)
			var corners: Array[Vector3] = []
			var uvs: Array[Vector2] = []
			var colors: Array[Color] = []
			for point: Vector2 in [from, from + Vector2(size.x, 0.0), from + size,
					from + Vector2(0.0, size.y)]:
				corners.append(Vector3(point.x, y, point.y))
				uvs.append(point / units)
				colors.append(_shade(color, point))
			part.quad_colored(corners, uvs, colors)


# Manchas grandes de luz y sombra, y otras más chicas que tiran a seco o a fresco.
func _shade(color: Color, point: Vector2) -> Color:
	var value: float = 1.0 + _noise.get_noise_2d(point.x, point.y) * 0.3
	var warm: float = _noise.get_noise_2d(point.x * 2.7 + 913.0, point.y * 2.7) * 0.2
	return Color(color.r * value * (1.0 + warm), color.g * value,
			color.b * value * (1.0 - warm))


static func _rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2] - values[0], values[3] - values[1])


# Piso en baldosas grandes; alrededor, un borde que llega al horizonte sin mapa de luz.
func _add_ground() -> void:
	var setup: Dictionary = _data["ground"]
	var area: Rect2 = _rect(setup["rect"])
	var color := Color(setup["color"])
	var family: String = setup["family"]
	var units: float = Materials.FAMILIES[family]["units"]
	var columns: int = ceili(area.size.x / GROUND_TILE)
	var rows: int = ceili(area.size.y / GROUND_TILE)
	var size := Vector2(area.size.x / columns, area.size.y / rows)
	for column: int in columns:
		for row: int in rows:
			var part := Part.new()
			var tile := Rect2(area.position + size * Vector2(column, row), size)
			if family == "grass":
				_lawn(part, tile, GROUND_Y, color, units, 16.0)
			else:
				_flat(part, tile, GROUND_Y, color, units)
			# El piso no hace sombra sobre nada.
			_add_part(part, family, "piso_%d_%d" % [column, row], GROUND_TEXEL).cast_shadow = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var far: float = setup.get("outer", 1500.0)
	var outer := Part.new()
	for rect: Rect2 in [Rect2(-far, -far, far * 2.0, area.position.y + far),
			Rect2(-far, area.end.y, far * 2.0, far - area.end.y),
			Rect2(-far, area.position.y, area.position.x + far, area.size.y),
			Rect2(area.end.x, area.position.y, far - area.end.x, area.size.y)]:
		_lawn(outer, rect, GROUND_Y, color.darkened(0.08), units, 90.0)
	var node: MeshInstance3D = _add_part(outer, family, "horizonte", 0.0)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_patches() -> void:
	var parts: Dictionary = {}
	var patches: Array = _data.get("patches", [])
	for index: int in patches.size():
		var patch: Dictionary = patches[index]
		var family: String = patch["family"]
		if family == "water" or (family == "sand" and patch.has("circle")):
			continue
		var units: float = Materials.FAMILIES[family]["units"]
		# Cada una apenas sobre la anterior: si se pisan, no parpadean.
		var y: float = float(patch.get("top", 0.0)) + PATCH_Y + index * 0.003
		var color := Color(patch["color"])
		if not parts.has(family):
			parts[family] = Part.new()
		var part: Part = parts[family]
		if patch.has("circle"):
			var circle: Array = patch["circle"]
			var center := Vector3(circle[0], y, circle[1])
			for step: int in 32:
				var a: Vector3 = center + Vector3(cos(TAU * step / 32), 0.0,
						sin(TAU * step / 32)) * circle[2]
				var b: Vector3 = center + Vector3(cos(TAU * (step + 1) / 32), 0.0,
						sin(TAU * (step + 1) / 32)) * circle[2]
				var corners: Array[Vector3] = [center, a, b, center]
				var uvs: Array[Vector2] = []
				for point: Vector3 in corners:
					uvs.append(Vector2(point.x, point.z) / units)
				part.quad([corners[0], corners[1], corners[2], corners[3]], uvs, color)
		elif family == "grass":
			_lawn(part, _rect(patch["rect"]), y, color, units, 12.0)
		else:
			_flat(part, _rect(patch["rect"]), y, color, units)
	for family: String in parts:
		var node: MeshInstance3D = _add_part(parts[family], family, "zonas_" + family,
				GROUND_TEXEL)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_blobs(patches, "water", "puddle", "charcos")
	_add_blobs(patches, "sand", "sand", "arena_suelta")


# Los círculos de una familia en una sola malla: su unión, con el borde irregular. En los
# charcos el alfa del vértice separa la lámina de agua de la franja mojada que la rodea; lo
# demás es opaco y se recorta por celdas.
func _add_blobs(patches: Array, family: String, drawn: String, label: String) -> void:
	var circles: Array[Vector4] = []
	var area := Rect2()
	var color := Color.WHITE
	for patch: Dictionary in patches:
		if patch["family"] != family or not patch.has("circle"):
			continue
		var circle: Array = patch["circle"]
		var spot := Vector4(circle[0], circle[1], circle[2], patch.get("top", 0.0))
		var box := Rect2(spot.x, spot.y, 0.0, 0.0).grow(spot.z + 4.0)
		area = box if circles.is_empty() else area.merge(box)
		circles.append(spot)
		color = Color(patch["color"])
	if circles.is_empty():
		return
	var film: bool = drawn == "puddle"
	var step: float = 0.8 if film else 0.6
	var units: float = Materials.FAMILIES[drawn]["units"]
	var part := Part.new()
	for x: int in range(floori(area.position.x / step), ceili(area.end.x / step)):
		for z: int in range(floori(area.position.y / step), ceili(area.end.y / step)):
			var corners: Array[Vector3] = []
			var uvs: Array[Vector2] = []
			var colors: Array[Color] = []
			var seen: float = 0.0
			for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]:
				var at: Vector2 = (Vector2(x, z) + corner) * step
				var inside: float = -INF
				var top: float = 0.0
				for circle: Vector4 in circles:
					var depth: float = circle.z - at.distance_to(Vector2(circle.x, circle.y))
					if depth > inside:
						inside = depth
						top = circle.w
				inside += _noise.get_noise_2d(at.x * 16.0, at.y * 16.0) * 2.6
				var alpha: float = smoothstep(-2.5, 0.0, inside) * 0.34 \
						+ smoothstep(-0.3, 0.5, inside) * 0.4 if film else float(inside > 0.0)
				seen += alpha
				corners.append(Vector3(at.x, top + 0.02, at.y))
				uvs.append(at / units)
				colors.append(Color(1.0, 1.0, 1.0, alpha) if film else color)
			# Lo opaco entra si la mayor parte de la celda queda adentro.
			if seen > (0.01 if film else 1.9):
				part.quad_colored(corners, uvs, colors)
	var node: MeshInstance3D = _add_part(part, drawn, label, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if film \
			else GeometryInstance3D.GI_MODE_DYNAMIC


# Calzada de los tramos elevados: tablero, banquinas, cantos y base, según "deck_styles".
func _add_decks() -> void:
	var track: TrackDefinition = _track.definition
	var count: int = _track.segment_count()
	var step: float = track.length() / count
	var half: float = track.half_width
	var styles: Array = _data.get("deck_styles", [])
	# La arena no tiene calzada que sostener.
	if track.is_arena():
		return
	var parts: Dictionary = {}
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		if not (_track.is_elevated(from) or _track.is_elevated(to)):
			continue
		var style: Dictionary = styles[0]
		for other: Dictionary in styles:
			if from >= float(other["from"]):
				style = other
		var family: String = style["family"]
		var units: float = Materials.FAMILIES[family]["units"]
		var key: String = "%s_%d" % [family, floori(from / DECK_CHUNK)]
		if not parts.has(key):
			parts[key] = [family, Part.new()]
		var part: Part = parts[key][1]
		var colors: Array = style["colors"]
		var tone := Color(colors[floori(from / float(style["block"])) % colors.size()])
		var rim := Color(style["rim"])
		var shoulder: float = ThemedTrack.SHOULDER
		var height: float = track.point_at(from).y - _track.ground_height(track.point_at(from))
		var depth: float = clampf(height, 0.1, DECK_DEPTH)
		for band: Array in [[-half, half, tone], [-shoulder, -half, rim], [half, shoulder, rim]]:
			_band(part, from, to, band[0], DECK_Y, band[1], DECK_Y, band[2], units)
		if height > 0.3:
			_band(part, from, to, -shoulder, DECK_Y - depth, -shoulder, DECK_Y, rim, units)
			_band(part, from, to, shoulder, DECK_Y, shoulder, DECK_Y - depth, rim, units)
			_band(part, from, to, shoulder, DECK_Y - depth, -shoulder, DECK_Y - depth,
					rim.darkened(0.3), units)
	for key: String in parts:
		_add_part(parts[key][1], parts[key][0], "tablero_" + key, DECK_TEXEL)


# Rampas de una arena (RF-102), con el aspecto del primer tablero del ambiente.
func _add_ramps() -> void:
	var ramps: Array = _data.get("ramps", [])
	if ramps.is_empty():
		return
	var style: Dictionary = _data["deck_styles"][0]
	var family: String = style["family"]
	var units: float = Materials.FAMILIES[family]["units"]
	var colors: Array = style["colors"]
	for index: int in ramps.size():
		var part := Part.new()
		for face: Dictionary in ArenaRamps.faces(ramps[index]):
			var tone: Color = Color(colors[int(face["piece"]) % colors.size()]) if face["top"] \
					else Color(style["rim"])
			var uvs: Array[Vector2] = []
			for uv: Vector2 in face["uv"]:
				uvs.append(uv / units)
			part.quad(face["points"], uvs, tone)
		_add_part(part, family, "rampa_%d" % index, DECK_TEXEL)


# Franja entre dos líneas paralelas a la curva, cada una con costado y altura.
func _band(part: Part, from: float, to: float, left: float, low: float, right: float,
		high: float, color: Color, units: float) -> void:
	var width: float = Vector2(right - left, high - low).length()
	part.quad([_track.at(from, left, low), _track.at(to, left, low), _track.at(to, right, high),
			_track.at(from, right, high)], [Vector2(from, 0.0) / units, Vector2(to, 0.0) / units,
			Vector2(to, width) / units, Vector2(from, width) / units], color)


func _add_platforms_and_jumps() -> void:
	for platform: Dictionary in _data.get("platforms", []):
		_place("platform_%s" % platform["name"], Transform3D.IDENTITY)
	var track: TrackDefinition = _track.definition
	for jump: Dictionary in _track.jumps:
		var start: float = _track.jump_start(jump)
		var forward: Vector3 = track.direction_at(start)
		var side: Vector3 = track.side_at(start)
		_place("jump_%s" % jump["model"], Transform3D(Basis(forward, side.cross(forward), side),
				_track.at(start, 0.0, 0.0)))


# Tramos enteros apilados y uno último recortado en alto.
func _add_supports() -> void:
	var kind: String = _data.get("supports", {}).get("kind", "")
	for support: Dictionary in _track.supports:
		var height: float = support["height"]
		var base: Vector3 = support["base"]
		var turn := Basis(Vector3.UP, support["turn"])
		var y: float = 0.0
		while y < height - 0.05:
			var piece: float = minf(3.0, height - y)
			_place("support_" + kind, Transform3D(turn * Basis.from_scale(
					Vector3(1.0, piece / 3.0, 1.0)), base + Vector3.UP * y), true)
			y += piece


func _add_objects() -> void:
	for item: Dictionary in _data.get("objects", []):
		_place(item["model"], ThemedTrack.object_transform(item), item.get("gi", "") == "probe",
				item.get("texel", 0.0))


# Copias en fila: cercos, árboles y matas del fondo. Las que pisarían la calzada no se ponen.
func _add_rows() -> void:
	var road: RoadClearance = RoadClearance.new(_track.definition)
	var random := RandomNumberGenerator.new()
	random.seed = 17
	for row: Dictionary in _data.get("rows", []):
		var from: Vector3 = ThemedTrack.vector(row["from"])
		var to: Vector3 = ThemedTrack.vector(row["to"])
		var count: int = maxi(1, roundi(from.distance_to(to) / float(row["spacing"])))
		var along: Vector3 = (to - from).normalized()
		var jitter: float = row.get("jitter", 0.0)
		for index: int in count:
			var spot: Vector3 = from.lerp(to, (index + 0.5) / count)
			var yaw: float = atan2(-along.z, along.x)
			var size: float = 1.0
			if jitter > 0.0:
				spot += Vector3(random.randf_range(-jitter, jitter), 0.0,
						random.randf_range(-jitter, jitter) * 0.5)
				yaw = random.randf() * TAU
				size = random.randf_range(0.8, 1.2)
			var placement := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), spot)
			if _track.definition.is_arena():
				if _blocks_ramp(row["model"], placement):
					continue
			elif road.intrusion(_sources[row["model"]], placement) > 0.0:
				continue
			_place(row["model"], placement, row.get("gi", "") == "probe")


# Si algún vértice del modelo cae sobre una rampa de la arena.
func _blocks_ramp(model: String, placement: Transform3D) -> bool:
	var ramps: Array = _data.get("ramps", [])
	var source: Mesh = _sources[model]
	for surface: int in source.get_surface_count():
		for vertex: Vector3 in source.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if ArenaRamps.any_covers(ramps, placement * vertex, 1.0):
				return true
	return false


# Siembra de objetos chicos: fuera de la calzada, sin sombra, en celdas que se descartan solas.
func _add_scatter() -> void:
	var track: TrackDefinition = _track.definition
	# Muestras de la curva en una grilla, para medir distancias sin recorrerla entera.
	var samples: Dictionary = {}
	var offset: float = 0.0
	var arena: bool = track.is_arena()
	while not arena and offset < track.length():
		var point: Vector3 = track.point_at(offset)
		var cell := Vector2i(floori(point.x / 50.0), floori(point.z / 50.0))
		if not samples.has(cell):
			samples[cell] = []
		samples[cell].append(point)
		offset += 3.0
	for entry: Dictionary in _data.get("scatter", []):
		var random := RandomNumberGenerator.new()
		random.seed = int(entry["seed"])
		var area: Rect2 = _rect(entry["rect"])
		var margin: float = track.half_width + float(entry.get("margin", 3.0))
		# Sin calzada, lo que se concentraba junto a ella va por todo su rectángulo.
		var near: float = 0.0 if arena else entry.get("near", 0.0)
		var on: String = entry.get("on", "")
		# Altura de la siembra: 0, el piso; si no, la tapa de un mueble o una vereda.
		var top: float = entry.get("top", 0.0)
		var scale: Array = entry.get("scale", [1.0, 1.0])
		var cells: Dictionary = {}
		var placed: int = 0
		for attempt: int in int(entry["count"]) * 6:
			if placed >= int(entry["count"]):
				break
			var spot := Vector3(random.randf_range(area.position.x, area.end.x), 0.0,
					random.randf_range(area.position.y, area.end.y))
			if arena and ArenaRamps.any_covers(_data.get("ramps", []), spot, 1.0):
				continue
			var away: float = _road_distance(samples, spot, top)
			if away < margin or (near > 0.0 and away > near) or not _is_bare(spot, on, top):
				continue
			placed += 1
			var cell := Vector2i(floori(spot.x / SCATTER_CELL), floori(spot.z / SCATTER_CELL))
			if not cells.has(cell):
				cells[cell] = [] as Array[Transform3D]
			var size: float = random.randf_range(scale[0], scale[1])
			var center := Vector3((cell.x + 0.5) * SCATTER_CELL, 0.0, (cell.y + 0.5) * SCATTER_CELL)
			(cells[cell] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP,
					random.randf() * TAU).scaled(Vector3.ONE * size),
					spot - center + Vector3.UP * (top + GROUND_Y)))
		var mesh: ArrayMesh = _mesh(entry["model"], 0.0)
		for cell: Vector2i in cells:
			var transforms: Array[Transform3D] = cells[cell]
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = transforms.size()
			for index: int in transforms.size():
				multi.set_instance_transform(index, transforms[index])
			_count += 1
			var label: String = "%s_%d" % [entry["model"], _count]
			var node := MultiMeshInstance3D.new()
			node.name = label
			node.multimesh = multi
			node.position = Vector3((cell.x + 0.5) * SCATTER_CELL, 0.0,
					(cell.y + 0.5) * SCATTER_CELL)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			node.visibility_range_end = float(entry.get("range", 150.0))
			node.visibility_range_end_margin = 20.0
			_baked.add_child(node)
		if placed < int(entry["count"]):
			print("%s: %d de %d" % [entry["model"], placed, int(entry["count"])])


# Distancia en planta a la calzada más cercana a esa altura (hasta 100 u).
func _road_distance(samples: Dictionary, spot: Vector3, top: float) -> float:
	var best: float = 10000.0
	var middle := Vector2i(floori(spot.x / 50.0), floori(spot.z / 50.0))
	for x: int in range(-2, 3):
		for z: int in range(-2, 3):
			for point: Vector3 in samples.get(middle + Vector2i(x, z), []):
				if absf(point.y - top) < 6.0:
					best = minf(best,
							Vector2(point.x - spot.x, point.z - spot.z).length_squared())
	return sqrt(best)


# on: familia de la zona donde va ("" solo césped; "any" cualquier suelo).
func _is_bare(spot: Vector3, on: String, top: float) -> bool:
	var inside: String = ""
	for patch: Dictionary in _data.get("patches", []):
		if is_equal_approx(patch.get("top", 0.0), top) and ThemedTrack.patch_covers(patch, spot):
			inside = patch["family"]
	if on != "any" and inside != on and not (on == "" and inside == "grass"):
		return false
	var held: bool = top == 0.0
	for platform: Dictionary in _data.get("platforms", []):
		if ThemedTrack.in_rect(platform["rect"], spot):
			held = held or is_equal_approx(platform["top"], top)
			if platform.get("block", false) and float(platform["top"]) > top:
				return false
		for leg: Array in platform.get("legs", []):
			if Vector2(spot.x - leg[0], spot.z - leg[1]).length() < float(leg[2]) + 1.0:
				return false
	for item: Dictionary in _data.get("objects", []):
		var reach: float = 0.0
		for box: Array in item.get("boxes", []):
			reach = maxf(reach, minf(box[3], box[5]) * 0.5)
		for cylinder: Array in item.get("cylinders", []):
			# La copa no ocupa el piso: solo el tronco.
			reach = maxf(reach, cylinder[3])
		if reach > 0.0 and Vector2(spot.x - item["at"][0], spot.z - item["at"][2]).length() \
				< reach * float(item.get("scale", 1.0)) and absf(item["at"][1] - top) < 1.0:
			return false
	return held


# Luces sin sombra propia bajo mesas, camas y camillas, a lo largo de la calzada.
func _add_under_lights() -> void:
	var track: TrackDefinition = _track.definition
	var energy: float = UNDER_ENERGY if _sources.has("bg_ceiling") else UNDER_ENERGY_OUTDOORS
	for platform: Dictionary in _data.get("platforms", []):
		if platform.get("block", false):
			continue
		var top: float = platform["top"]
		if track.is_arena():
			var rect: Rect2 = _rect(platform["rect"]).intersection(track.arena)
			var columns: int = ceili(rect.size.x / ARENA_UNDER_SPACING)
			var rows: int = ceili(rect.size.y / ARENA_UNDER_SPACING)
			for column: int in columns:
				for row: int in rows:
					var at: Vector2 = rect.position + rect.size \
							* Vector2((column + 0.5) / columns, (row + 0.5) / rows)
					_add_under_light(Vector3(at.x, top * 0.5, at.y), energy)
			continue
		var placed: Array[Vector3] = []
		var offset: float = 0.0
		while offset < track.length():
			var spot: Vector3 = track.point_at(offset)
			offset += 4.0
			if spot.y > top - 8.0 or not ThemedTrack.in_rect(platform["rect"], spot):
				continue
			# A media altura: más arriba queda dentro de los travesaños del mueble.
			spot.y = top * 0.5
			if placed.any(func(other: Vector3) -> bool:
					return other.distance_to(spot) < UNDER_SPACING):
				continue
			placed.append(spot)
			_add_under_light(spot, energy)


func _add_under_light(spot: Vector3, energy: float) -> void:
	var light := OmniLight3D.new()
	light.name = "UnderLight"
	light.position = spot
	light.omni_range = UNDER_RANGE
	light.omni_attenuation = 0.8
	light.light_color = Color(_data["lights"]["sun"]["color"]).lerp(Color.WHITE, 0.4)
	light.light_energy = energy
	light.light_specular = 0.0
	light.light_bake_mode = Light3D.BAKE_STATIC
	_baked.add_child(light, true)


# Luces, sondas y LightmapGI: quedan en la escena, con el mismo ajuste horneado.
func _add_light_nodes() -> void:
	var lights := Node3D.new()
	_track.add_lights(lights)
	for light: Node in lights.get_children():
		lights.remove_child(light)
		_baked.add_child(light, true)
	lights.free()

	var setup: Dictionary = _data["lights"]
	var lightmap := LightmapGI.new()
	lightmap.name = "LightmapGI"
	lightmap.quality = LightmapGI.BAKE_QUALITY_HIGH
	lightmap.bounces = 3
	# Sin direccionalidad ocupa la cuarta parte; el sol es dinámico y marca el relieve.
	lightmap.directional = false
	lightmap.use_denoiser = true
	lightmap.interior = false
	lightmap.max_texture_size = 2048
	lightmap.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
	lightmap.environment_custom_color = Color(setup["ambient"])
	lightmap.environment_custom_energy = setup.get("sky_energy", 1.2)
	lightmap.bounce_indirect_energy = setup.get("bounce_energy", 1.2)
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_DISABLED
	_baked.add_child(lightmap)

	# Sondas a lo largo de la pista, a la altura de autos y aviones.
	var track: TrackDefinition = _track.definition
	var offset: float = 0.0
	if track.is_arena():
		for spot: Vector3 in ThemeProbes.arena_points(track, _track.create_world()):
			var probe := LightmapProbe.new()
			probe.position = spot
			_baked.add_child(probe, true)
	while not track.is_arena() and offset < track.length():
		for height: float in [1.5, 9.0]:
			var probe := LightmapProbe.new()
			probe.position = track.point_at(offset) + Vector3.UP * height
			_baked.add_child(probe, true)
		offset += 20.0
	# Y una grilla rala para el follaje y lo chico lejos de la pista.
	var area: Rect2 = _rect(_data["ground"]["rect"]).grow(110.0)
	for x: float in range(area.position.x, area.end.x + 1.0, 120.0):
		for z: float in range(area.position.y, area.end.y + 1.0, 120.0):
			for height: float in [6.0, 90.0]:
				var probe := LightmapProbe.new()
				probe.position = Vector3(x, height, z)
				_baked.add_child(probe, true)

	var indoors: bool = _sources.has("bg_ceiling")
	ReflectionProbes.add(_baked, ThemeProbes.boxes(track, _data,
			_track.create_world() if track.is_arena() else null), indoors)
