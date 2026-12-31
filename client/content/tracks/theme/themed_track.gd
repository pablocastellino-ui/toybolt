extends "res://content/tracks/track_builder.gd"
## Pista temática definida por datos (content/tracks/<id>/<id>.json; ver
## docs/flujo-escenarios.md). Arma aquí las colisiones y los datos de carrera: el servidor no
## lleva arte. Lo visual lo genera tools/bake_theme.gd a partir de los mismos datos.

const TrackPath: GDScript = preload("res://content/tracks/theme/track_path.gd")
const TrackMovables: GDScript = preload("res://content/tracks/theme/track_movables.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")
const ArenaScatter: GDScript = preload("res://content/tracks/arena_scatter.gd")
const CapsuleScatter: GDScript = preload("res://content/tracks/capsule_scatter.gd")
const TrackGuide: GDScript = preload("res://content/tracks/track_guide.gd")
const SURFACE_DIR: String = "res://content/tracks/surfaces/%s.tres"
## Con load(): el servidor exportado no lleva presentation/ ni assets/.
const AMBIENCE: String = "res://presentation/kitchen_ambience.gd"
const RENDER_FIXER: String = "res://presentation/render_pipeline_fixer.gd"
const MATERIALS: String = "res://presentation/theme_materials.gd"
const MOVABLE_MODELS: String = "res://presentation/movable_models.gd"

## La calzada va apenas sobre el piso y los muebles.
const SURFACE_GAP: float = 0.03
const BRIDGE_GAP: float = 0.06
const SHOULDER: float = 12.5
## Franjas a lo ancho: cada una toma la superficie de la zona que pisa.
const BANDS: int = 4
const CAPSULE_OUTSIDE: float = 0.4
const REPAIRS_PER_LAP: int = 2
const SUPPORT_SEGMENT: float = 3.0
## Arenas: margen desde el borde del piso y desde la cara interior de los muros.
const ARENA_MARGIN: float = 6.0
const WALL_MARGIN: float = 2.0

@export var track_id: String = ""

var data: Dictionary = {}
## Saltos con "at" ya como Vector3 (formato de RAMPS de la Cocina).
var jumps: Array[Dictionary] = []
## Apoyos de los tramos elevados: {"base": Vector3, "height": float, "turn": float}.
var supports: Array[Dictionary] = []


## Ambiente de un recorrido: "bedroom_2" usa los modelos de "bedroom".
static func environment(id: String) -> String:
	return id.trim_suffix("_arena").trim_suffix("_2").trim_suffix("_3")


static func data_path(id: String) -> String:
	return "res://content/tracks/%s/%s.json" % [id, id]


## Datos completos de un recorrido. Los alternativos traen "base": toman todo lo del
## ambiente, reemplazan lo que definen, quitan los objetos de "omit" (x, z) y corren o giran
## los de "move" (x, z, x nueva, z nueva, giro).
static func load_data(id: String) -> Dictionary:
	var own: Dictionary = (load(data_path(id)) as JSON).data
	if not own.has("base"):
		return own
	var result: Dictionary = (load(data_path(own["base"])) as JSON).data.duplicate()
	result.merge(own, true)
	var omitted: Array[Vector2] = []
	for spot: Array in own.get("omit", []):
		omitted.append(Vector2(spot[0], spot[1]))
	result["objects"] = (result["objects"] as Array).filter(func(item: Dictionary) -> bool:
		return not omitted.has(Vector2(item["at"][0], item["at"][2])))
	for move: Array in own.get("move", []):
		result["objects"] = (result["objects"] as Array).map(
				func(item: Dictionary) -> Dictionary: return _moved(item, move))
	return result


static func _moved(item: Dictionary, move: Array) -> Dictionary:
	if item["at"][0] != move[0] or item["at"][2] != move[1]:
		return item
	var copy: Dictionary = item.duplicate()
	copy["at"] = [move[2], item["at"][1], move[3]]
	copy["turn"] = move[4]
	return copy


static func baked_path(id: String) -> String:
	return "res://content/tracks/%s/%s_baked.scn" % [id, id]


static func model_path(id: String) -> String:
	return "res://assets/tracks/%s/%s.glb" % [environment(id), environment(id)]


static func vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func ramps() -> Array[Dictionary]:
	return jumps


func _populate() -> void:
	definition.environment = environment(track_id)
	data = load_data(track_id)
	if data.get("arena", false):
		_populate_arena()
		return
	var vertices: Array[Vector4] = []
	for item: Array in data["vertices"]:
		vertices.append(Vector4(item[0], item[1], item[2], item[3]))
	definition.curve = TrackPath.create(vertices)
	definition.half_width = data.get("half_width", 10.0)
	definition.corridor_half_width = data.get("corridor_half_width", 28.0)
	definition.gate_half_width = data.get("gate_half_width", 28.0)
	definition.corridor_min_height = data.get("corridor_min_height", 4.0)
	definition.corridor_max_height = data.get("corridor_max_height", 42.0)
	definition.fall_depth = data.get("fall_depth", 9.0)
	definition.prepare()
	jumps.clear()
	for item: Dictionary in data.get("jumps", []):
		var jump: Dictionary = item.duplicate()
		jump["at"] = vector(item["at"])
		jumps.append(jump)
	_add_ground()
	_add_patches()
	_add_platforms()
	_add_road()
	_add_supports()
	_add_objects()
	for jump: Dictionary in jumps:
		add_jump(jump_start(jump), jump, Color("#B9683F"))
	spread_checkpoints(float(data.get("checkpoint_spacing", CHECKPOINT_SPACING)))
	place_spawns()
	var world: SimWorld = create_world()
	var capsules: Dictionary = data.get("capsules", {})
	CapsuleScatter.build(definition, world, int(capsules.get("seed", 14)),
			int(capsules.get("cells", 40)), CAPSULE_OUTSIDE, REPAIRS_PER_LAP)
	_add_loose(world)


# Arena de batalla (RF-101): el ambiente sin calzada, saltos, apoyos ni guía, con rampas.
func _populate_arena() -> void:
	definition.arena = arena_area(data)
	definition.curve = ArenaScatter.loop(definition.arena)
	definition.half_width = data.get("half_width", 10.0)
	# Sin corredor: los vehículos circulan por toda la arena.
	definition.corridor_half_width = definition.arena.size.length()
	definition.gate_half_width = definition.arena.size.length()
	definition.corridor_min_height = data.get("corridor_min_height", 4.0)
	definition.corridor_max_height = data.get("corridor_max_height", 42.0)
	definition.fall_depth = INF
	definition.prepare()
	jumps.clear()
	supports.clear()
	_add_ground()
	_add_patches()
	_add_platforms()
	_add_objects()
	ArenaRamps.add_collision(self, data.get("ramps", []))
	var kinds: Array[String] = []
	for zone_kinds: Array in data.get("loose", {}).get("kinds", {}).values():
		for kind: String in zone_kinds:
			if not kinds.has(kind):
				kinds.append(kind)
	ArenaScatter.build(definition, create_world(), data.get("ramps", []),
			int(data.get("capsules", {}).get("seed", 14)), kinds)


## Interior transitable: el piso menos un margen, o menos donde haya un muro más adentro.
static func arena_area(source: Dictionary) -> Rect2:
	var ground: Array = source["ground"]["rect"]
	var low := Vector2(ground[0] + ARENA_MARGIN, ground[1] + ARENA_MARGIN)
	var high := Vector2(ground[2] - ARENA_MARGIN, ground[3] - ARENA_MARGIN)
	for wall: Array in source.get("walls", []):
		# Cada muro cierra el lado hacia el que corre.
		if wall[2] - wall[0] > wall[3] - wall[1]:
			if wall[1] + wall[3] < ground[1] + ground[3]:
				low.y = maxf(low.y, wall[3] + WALL_MARGIN)
			else:
				high.y = minf(high.y, wall[1] - WALL_MARGIN)
		elif wall[0] + wall[2] < ground[0] + ground[2]:
			low.x = maxf(low.x, wall[2] + WALL_MARGIN)
		else:
			high.x = minf(high.x, wall[0] - WALL_MARGIN)
	return Rect2(low, high - low)


func jump_start(jump: Dictionary) -> float:
	return definition.closest_offset(jump["at"])


## Altura del mueble o del piso bajo un punto de la calzada.
func ground_height(point: Vector3) -> float:
	var height: float = 0.0
	for platform: Dictionary in data.get("platforms", []):
		var top: float = platform["top"]
		if point.y > top - 4.0 and top > height and in_rect(platform["rect"], point):
			height = top
	return height


static func in_rect(rect: Array, point: Vector3) -> bool:
	return point.x >= rect[0] and point.z >= rect[1] and point.x <= rect[2] \
			and point.z <= rect[3]


## Si la zona (rect o circle en planta) cubre el punto.
static func patch_covers(patch: Dictionary, point: Vector3) -> bool:
	if patch.has("circle"):
		var circle: Array = patch["circle"]
		return Vector2(point.x - circle[0], point.z - circle[1]).length() <= circle[2]
	return in_rect(patch["rect"], point)


## Distancia en planta desde un punto hasta el eje, contando solo la calzada a menos de
## band en altura. Sirve para no poner objetos encima de ella.
func clearance(point: Vector3, band: float = 8.0) -> float:
	var best: float = INF
	var offset: float = 0.0
	while offset < definition.length():
		var other: Vector3 = definition.point_at(offset)
		if absf(other.y - point.y) < band:
			best = minf(best, Vector2(other.x - point.x, other.z - point.z).length_squared())
		offset += 3.0
	return sqrt(best)


## La calzada necesita estructura propia si el eje o algún borde queda en el aire.
func is_elevated(offset: float) -> bool:
	var half: float = definition.half_width
	for lateral: float in [-half, 0.0, half]:
		var point: Vector3 = at(offset, lateral, 0.0)
		if absf(point.y - ground_height(point)) > BRIDGE_GAP:
			return true
	return false


# Piso: una caja que llega a ras de la calzada, para salir y volver sin escalón.
func _add_ground() -> void:
	var rect: Array = data["ground"]["rect"]
	add_solid_box(Transform3D(Basis.IDENTITY, Vector3((rect[0] + rect[2]) * 0.5,
			-SURFACE_GAP - 2.0, (rect[1] + rect[3]) * 0.5)),
			Vector3(rect[2] - rect[0], 4.0, rect[3] - rect[1]))
	for wall: Array in data.get("walls", []):
		add_solid_box(Transform3D(Basis.IDENTITY, Vector3((wall[0] + wall[2]) * 0.5,
				wall[4] * 0.5, (wall[1] + wall[3]) * 0.5)),
				Vector3(wall[2] - wall[0], wall[4], wall[3] - wall[1]))


# Superficies que frenan: una lámina apenas sobre el piso o el mueble, bajo la calzada.
func _add_patches() -> void:
	for patch: Dictionary in data.get("patches", []):
		if not patch.has("surface"):
			continue
		var surface: SurfaceProperties = load(SURFACE_DIR % patch["surface"])
		var y: float = float(patch.get("top", 0.0)) - 0.02 - 0.25
		if patch.has("circle"):
			var circle: Array = patch["circle"]
			var shape := CylinderShape3D.new()
			shape.radius = circle[2]
			shape.height = 0.5
			_add_static(shape, Transform3D(Basis.IDENTITY, Vector3(circle[0], y, circle[1])),
					surface)
			continue
		var rect: Array = patch["rect"]
		add_solid_box(Transform3D(Basis.IDENTITY, Vector3((rect[0] + rect[2]) * 0.5, y,
				(rect[1] + rect[3]) * 0.5)), Vector3(rect[2] - rect[0], 0.5, rect[3] - rect[1]),
				surface)


func _add_platforms() -> void:
	for platform: Dictionary in data.get("platforms", []):
		var rect: Array = platform["rect"]
		var top: float = float(platform["top"]) - SURFACE_GAP
		var block: bool = platform.get("block", false)
		var thickness: float = top if block else float(platform.get("thickness", 2.0))
		add_solid_box(Transform3D(Basis.IDENTITY, Vector3((rect[0] + rect[2]) * 0.5,
				top - thickness * 0.5, (rect[1] + rect[3]) * 0.5)),
				Vector3(rect[2] - rect[0], thickness, rect[3] - rect[1]))
		# Patas: x, z y radio; llegan hasta el piso.
		for leg: Array in platform.get("legs", []):
			var shape := CylinderShape3D.new()
			shape.radius = leg[2]
			shape.height = top - thickness
			_add_static(shape, Transform3D(Basis.IDENTITY,
					Vector3(leg[0], (top - thickness) * 0.5, leg[1])), HARD)


# Sobre el piso y los muebles solo hay colisión: el recorrido lo muestra la guía virtual. Los
# tramos elevados suman banquinas; su aspecto lo genera tools/bake_theme.gd.
func _add_road() -> void:
	var count: int = segment_count()
	var step: float = definition.length() / count
	var half: float = definition.half_width
	var groups: Dictionary = {}
	var slow: Array = data.get("patches", []).filter(
			func(patch: Dictionary) -> bool: return patch.has("surface"))
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		var high: bool = is_elevated(from) or is_elevated(to)
		for band: int in BANDS:
			var left: float = -half + half * 2.0 * band / BANDS
			var right: float = left + half * 2.0 / BANDS
			var middle: Vector3 = at(from + step * 0.5, (left + right) * 0.5, 0.0)
			var surface: SurfaceProperties = HARD
			for patch: Dictionary in slow:
				if absf(middle.y - float(patch.get("top", 0.0))) < 1.0 \
						and patch_covers(patch, middle):
					surface = load(SURFACE_DIR % patch["surface"])
			_road_quad(groups, surface, from, to, left, right)
		if high:
			for side: float in [-1.0, 1.0]:
				_road_quad(groups, HARD, from, to, side * half, side * SHOULDER)
	for surface: SurfaceProperties in groups:
		add_collision(groups[surface], surface)


func _road_quad(groups: Dictionary, surface: SurfaceProperties, from: float, to: float,
		left: float, right: float) -> void:
	var faces: PackedVector3Array = groups.get(surface, PackedVector3Array())
	add_quad(faces, at(from, left, 0.0), at(to, left, 0.0), at(to, right, 0.0),
			at(from, right, 0.0))
	groups[surface] = faces


func _add_supports() -> void:
	supports.clear()
	var setup: Dictionary = data.get("supports", {})
	if setup.is_empty():
		return
	var size: Array = setup["size"]
	var reach: float = maxf(size[0], size[1]) * 0.6
	var offset: float = 0.0
	while offset < definition.length():
		var point: Vector3 = definition.point_at(offset)
		# En las pendientes, el apoyo llega hasta el punto más bajo que cubre.
		var top: float = minf(point.y, minf(definition.point_at(offset - 10.0).y,
				definition.point_at(offset + 10.0).y)) - 1.7
		var base: float = ground_height(Vector3(point.x, top, point.z))
		if top - base > 1.0 and is_elevated(offset) and _is_free(point, reach):
			var forward: Vector3 = definition.direction_at(offset)
			var turn: float = atan2(-forward.z, forward.x)
			supports.append({"base": Vector3(point.x, base, point.z), "height": top - base,
					"turn": turn})
			add_solid_box(Transform3D(Basis(Vector3.UP, turn),
					Vector3(point.x, (top + base) * 0.5, point.z)),
					Vector3(size[0], top - base, size[1]))
		offset += float(setup.get("spacing", 30.0))


# Ningún tramo más bajo pasa cerca.
func _is_free(point: Vector3, reach: float) -> bool:
	var offset: float = 0.0
	while offset < definition.length():
		var other: Vector3 = definition.point_at(offset)
		if other.y < point.y - 4.0 and Vector2(other.x - point.x, other.z - point.z).length() \
				< SHOULDER + 3.0 + reach:
			return false
		offset += 3.0
	return true


## Lugar de un objeto de "objects": posición, giro y escala uniforme.
static func object_transform(item: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, deg_to_rad(item.get("turn", 0.0)))
	return Transform3D(basis.scaled(Vector3.ONE * float(item.get("scale", 1.0))),
			vector(item["at"]))


# Colisiones simples de los objetos grandes, en el espacio del modelo.
func _add_objects() -> void:
	for item: Dictionary in data.get("objects", []):
		var scale: float = item.get("scale", 1.0)
		var turn := Basis(Vector3.UP, deg_to_rad(item.get("turn", 0.0)))
		var origin: Vector3 = vector(item["at"])
		for box: Array in item.get("boxes", []):
			var center: Vector3 = origin + turn * Vector3(box[0], box[1], box[2]) * scale
			add_solid_box(Transform3D(turn, center), Vector3(box[3], box[4], box[5]) * scale)
		for cylinder: Array in item.get("cylinders", []):
			var shape := CylinderShape3D.new()
			shape.radius = float(cylinder[3]) * scale
			shape.height = float(cylinder[4]) * scale
			_add_static(shape, Transform3D(turn, origin
					+ turn * Vector3(cylinder[0], cylinder[1], cylinder[2]) * scale), HARD)


func _add_loose(world: SimWorld) -> void:
	var loose: Dictionary = data.get("loose", {})
	if loose.is_empty():
		return
	var zones: Array[Dictionary] = []
	zones.assign(loose["zones"])
	var tall: Array[String] = []
	tall.assign(loose.get("tall", []))
	var narrow: Array[String] = []
	narrow.assign(loose.get("narrow", []))
	TrackMovables.build(definition, world, zones, int(loose.get("seed", 86)), loose["kinds"],
			tall, narrow)


## Cambia la geometría por la escena horneada, registra las mallas de los obstáculos sueltos
## y agrega la guía, el ambiente y los ajustes de imagen. Las colisiones quedan.
func add_lighting() -> void:
	var baked: Node = null
	if ResourceLoader.exists(baked_path(track_id)):
		baked = (load(baked_path(track_id)) as PackedScene).instantiate()
		add_child(baked)
	else:
		add_lights(self)
	_register_loose_models()
	var placed: Array[Dictionary] = []
	for jump: Dictionary in jumps:
		var copy: Dictionary = jump.duplicate()
		copy["start"] = jump_start(jump)
		placed.append(copy)
	if not definition.is_arena():
		TrackGuide.new().build(self, placed, data.get("guide_contrast", 1.0))
	if baked != null:
		_add_ambience(baked)
	var fixer: Node = (load(RENDER_FIXER) as GDScript).new()
	fixer.name = "RenderFixer"
	add_child(fixer)
	fixer.call(&"apply", self, data.get("render", {}))


func _register_loose_models() -> void:
	if not ResourceLoader.exists(model_path(track_id)):
		return
	var materials: Object = (load(MATERIALS) as GDScript).new()
	var models: GDScript = load(MOVABLE_MODELS)
	var meshes: Dictionary = materials.call(&"load_meshes", model_path(track_id))
	for label: String in meshes:
		if label.begins_with("loose_"):
			models.call(&"register", StringName(label.trim_prefix("loose_")),
					materials.call(&"convert", meshes[label]))


func _add_ambience(baked: Node) -> void:
	var ambience: Node3D = (load(AMBIENCE) as GDScript).new()
	ambience.name = "Ambience"
	for light: Node in baked.find_children("*", "DirectionalLight3D", false, false):
		if (light as Light3D).light_bake_mode == Light3D.BAKE_DYNAMIC:
			ambience.set("sun", light)
	var lips: Array[Node3D] = []
	for jump: Dictionary in jumps:
		var lip := Marker3D.new()
		var offset: float = jump_start(jump) + float(jump["length"])
		lip.transform = Transform3D(heading_at(offset),
				at(offset, jump.get("lateral", 0.0), jump["height"]))
		add_child(lip)
		lips.append(lip)
	ambience.set("lips", lips)
	var path := Path3D.new()
	path.curve = definition.curve
	add_child(path)
	ambience.set("tour_path", path)
	add_child(ambience)


## Sol, relleno, lámparas y cielo de "lights"; el horneado usa estos mismos nodos.
func add_lights(parent: Node3D) -> void:
	var setup: Dictionary = data["lights"]
	var sky: Dictionary = setup["sky"]
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(sky["top"])
	sky_material.sky_horizon_color = Color(sky["horizon"])
	sky_material.ground_horizon_color = Color(sky.get("ground_horizon", sky["horizon"]))
	sky_material.ground_bottom_color = Color(sky["ground"])
	if sky.has("cover") and ResourceLoader.exists(sky["cover"]):
		sky_material.sky_cover = load(sky["cover"])
		sky_material.sky_cover_modulate = Color(sky.get("cover_color", "#ffffff"))
	var environment := Environment.new()
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(setup["ambient"])
	environment.ambient_light_energy = setup["ambient_energy"]
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Bruma por distancia: el borde del mundo se funde con el horizonte.
	var haze: Dictionary = setup.get("haze", {})
	if not haze.is_empty():
		environment.fog_enabled = true
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_light_color = Color(haze["color"])
		environment.fog_depth_begin = haze["begin"]
		environment.fog_depth_end = haze["end"]
		environment.fog_density = haze.get("amount", 1.0)
		environment.fog_sky_affect = haze.get("sky", 0.0)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	parent.add_child(world_environment)
	for key: String in ["sun", "fill"]:
		var item: Dictionary = setup[key]
		var light := DirectionalLight3D.new()
		light.rotation_degrees = vector(item["rotation"])
		light.light_color = Color(item["color"])
		light.light_energy = item["energy"]
		light.light_indirect_energy = item.get("indirect", 1.0)
		light.shadow_enabled = key == "sun"
		light.light_bake_mode = Light3D.BAKE_DYNAMIC if key == "sun" else Light3D.BAKE_STATIC
		parent.add_child(light, true)
	for item: Dictionary in setup.get("omni", []):
		var omni := OmniLight3D.new()
		omni.position = vector(item["at"])
		omni.omni_range = item["range"]
		omni.light_color = Color(item["color"])
		omni.light_energy = item["energy"]
		omni.light_bake_mode = Light3D.BAKE_STATIC
		parent.add_child(omni, true)
