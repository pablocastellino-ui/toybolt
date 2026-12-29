extends RefCounted
## Detalle del piso de la Cocina: migas y objetos chicos. Solo se ve: nada tiene colisión y
## todo queda fuera de la calzada.

const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const PROPS: String = "res://assets/kitchen/props/props.glb"
const MODELS: String = "res://assets/kitchen/props/jumps.glb"

const CRUMBS_PER_CLUSTER: int = 9
const CRUMB_DISTANCE: float = 160.0
## Distancia mínima al eje: nada de esto queda sobre la calzada.
const ROAD_CLEARANCE: float = 15.0

## Objeto, posición en planta y giro.
const LOOSE: Array[Array] = [
	["Crayon", Vector2(-76, 157), 0.5], ["Crayon", Vector2(64, 194), -0.9],
	["BottleCap", Vector2(-39, 158), 0.0], ["BottleCap", Vector2(88, 193), 0.0],
	["Clothespin", Vector2(6, 195), -0.6], ["Clothespin", Vector2(-208, 156), 1.2],
	["Pasta", Vector2(-28, 195), 0.4], ["Pasta", Vector2(-24.5, 197), 2.1],
	["Pasta", Vector2(-30, 198), 3.9], ["Pasta", Vector2(46, 192), 1.0],
	["Pasta", Vector2(78, 156), 2.6], ["Toothpick", Vector2(-86, 158), 0.9],
	["Toothpick", Vector2(38, 157), -0.4], ["Toothpick", Vector2(-10, 193), 1.9],
	["Cereal", Vector2(-62, 157), 0.0], ["Cereal", Vector2(-60.4, 156), 1.0],
	["Cereal", Vector2(-64, 155), 2.0], ["Cereal", Vector2(-61.7, 154), 0.5],
	["Cereal", Vector2(16, 157), 0.0], ["Cereal", Vector2(18.2, 156), 0.7],
	["Cereal", Vector2(56, 195), 0.3], ["Cereal", Vector2(58, 196.5), 1.4],
]


## Mallas del archivo de Blender, por nombre.
static func load_meshes(path: String = PROPS) -> Dictionary[String, Mesh]:
	var result: Dictionary[String, Mesh] = {}
	var scene: Node = (load(path) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		result[String(node.name)] = (node as MeshInstance3D).mesh
	scene.free()
	return result


## En los otros recorridos se quita lo que caería sobre la calzada.
static func add_loose(root: Node3D, meshes: Dictionary[String, Mesh],
		track: TrackDefinition) -> void:
	for data: Array in LOOSE:
		if Road.clearance(track, Vector3(data[1].x, 0.0, data[1].y)) < ROAD_CLEARANCE:
			continue
		var node := MeshInstance3D.new()
		node.name = data[0]
		node.mesh = meshes[data[0]]
		var spot: Vector2 = data[1]
		node.position = Vector3(spot.x, -Road.SURFACE_GAP, spot.y)
		node.rotation.y = data[2]
		_make_dynamic(node)
		root.add_child(node, true)


## Montoncitos de migas: un grupo por montón, para que cada uno tome la luz de su lugar.
static func add_crumbs(root: Node3D, meshes: Dictionary[String, Mesh], area: Rect2,
		clusters: int, random_seed: int, track: TrackDefinition) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var variants: Array[String] = ["CrumbA", "CrumbB", "CrumbC"]
	for cluster: int in clusters:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[variants[cluster % variants.size()]]
		multi.instance_count = CRUMBS_PER_CLUSTER
		for index: int in CRUMBS_PER_CLUSTER:
			# Una o dos grandes y muchas chicas.
			var size: float = lerpf(0.12, 0.6, pow(random.randf(), 2.5))
			var turn := Basis.from_euler(Vector3(random.randf_range(-0.4, 0.4),
					random.randf() * TAU, random.randf_range(-0.4, 0.4)))
			var away: float = 3.2 * pow(random.randf(), 0.7)
			var angle: float = random.randf() * TAU
			multi.set_instance_transform(index, Transform3D(turn.scaled(Vector3.ONE * size),
					Vector3(cos(angle) * away, 0.0, sin(angle) * away)))
		var node := MultiMeshInstance3D.new()
		node.name = "Migas"
		node.multimesh = multi
		node.position = Vector3(random.randf_range(area.position.x, area.end.x), 0.0,
				random.randf_range(area.position.y, area.end.y))
		if Road.clearance(track, node.position) < ROAD_CLEARANCE:
			node.free()
			continue
		node.visibility_range_end = CRUMB_DISTANCE
		_make_dynamic(node)
		root.add_child(node, true)


# Demasiado chicos para el mapa de luz: toman la luz de las sondas.
static func _make_dynamic(node: GeometryInstance3D) -> void:
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
