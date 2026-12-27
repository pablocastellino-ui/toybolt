extends RefCounted
## Detalle del sector de salida de la Cocina: listones del borde, migas y objetos chicos.
## Solo se ve: nada tiene colisión, y lo que mide más que una miga queda fuera de la calzada.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const PROPS: String = "res://assets/kitchen/props/props.glb"

const STICK_LENGTH: float = 8.0
## Tramo con listones: unidades antes de la salida y punto donde termina.
const STICKS_BEFORE: float = 40.0
const STICKS_END: Vector3 = Vector3(122, 0, 92)
const STICK_COLORS: Array[Color] = [Color("#D2B48C"), Color("#8C6B4E")]
const CRUMBS_PER_CLUSTER: int = 9
const CRUMB_DISTANCE: float = 160.0

## Objeto, posición en planta y giro.
const LOOSE: Array[Array] = [
	["Crayon", Vector2(-76, 125), 0.5], ["Crayon", Vector2(64, 97), -0.9],
	["BottleCap", Vector2(-39, 97.5), 0.0], ["BottleCap", Vector2(88, 123), 0.0],
	["Clothespin", Vector2(6, 125), -0.6], ["Clothespin", Vector2(-108, 97), 1.2],
	["Pasta", Vector2(-28, 124), 0.4], ["Pasta", Vector2(-24.5, 126), 2.1],
	["Pasta", Vector2(-30, 127.5), 3.9], ["Pasta", Vector2(46, 122), 1.0],
	["Pasta", Vector2(108, 118), 2.6], ["Toothpick", Vector2(-86, 98), 0.9],
	["Toothpick", Vector2(38, 98.5), -0.4], ["Toothpick", Vector2(-10, 122), 1.9],
	["Cereal", Vector2(-62, 97.4), 0.0], ["Cereal", Vector2(-60.4, 96.2), 1.0],
	["Cereal", Vector2(-64, 95.6), 2.0], ["Cereal", Vector2(-61.7, 94.4), 0.5],
	["Cereal", Vector2(16, 97.6), 0.0], ["Cereal", Vector2(18.2, 96.4), 0.7],
	["Cereal", Vector2(76, 121.8), 0.3], ["Cereal", Vector2(78, 123.4), 1.4],
]


static func sticks_from(track: TrackDefinition) -> float:
	return track.length() - STICKS_BEFORE


static func sticks_count(track: TrackDefinition) -> int:
	return roundi((track.closest_offset(STICKS_END) + STICKS_BEFORE) / STICK_LENGTH)


## Dice si en esa distancia los listones reemplazan al borde generado por código.
static func has_sticks(track: TrackDefinition, offset: float) -> bool:
	return fposmod(offset - sticks_from(track), track.length()) \
			< sticks_count(track) * STICK_LENGTH


## Mallas del archivo de Blender, por nombre.
static func load_meshes() -> Dictionary[String, Mesh]:
	var result: Dictionary[String, Mesh] = {}
	var scene: Node = (load(PROPS) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		result[String(node.name)] = (node as MeshInstance3D).mesh
	scene.free()
	return result


## Ubicación, color y variante de cada listón.
static func sticks(track_node: TrackBuilder) -> Array[Dictionary]:
	var track: TrackDefinition = track_node.definition
	var random := RandomNumberGenerator.new()
	random.seed = 31
	var result: Array[Dictionary] = []
	for index: int in sticks_count(track):
		var middle: float = fposmod(sticks_from(track) + (index + 0.5) * STICK_LENGTH,
				track.length())
		for side: float in [-1.0, 1.0]:
			var lateral: float = side * (Road.HALF_WIDTH + Road.RIM_WIDTH * 0.5)
			var before: Vector3 = track_node.at(middle - STICK_LENGTH * 0.5, lateral, 0.0)
			var after: Vector3 = track_node.at(middle + STICK_LENGTH * 0.5, lateral, 0.0)
			var along: Vector3 = (after - before).normalized()
			var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP)) \
					* Basis(Vector3.UP, random.randf_range(-0.012, 0.012))
			# En la curva los listones se acortan o estiran para no dejar huecos.
			basis.x *= before.distance_to(after) / STICK_LENGTH
			result.append({
				"mesh": "RimA" if random.randf() < 0.5 else "RimB",
				"placement": Transform3D(basis, (before + after) * 0.5),
				"color": STICK_COLORS[index % 2].darkened(random.randf_range(0.0, 0.12)),
			})
	return result


static func add_loose(root: Node3D, meshes: Dictionary[String, Mesh]) -> void:
	for data: Array in LOOSE:
		var node := MeshInstance3D.new()
		node.name = data[0]
		node.mesh = meshes[data[0]]
		var spot: Vector2 = data[1]
		node.position = Vector3(spot.x, -0.06, spot.y)
		node.rotation.y = data[2]
		_make_dynamic(node)
		root.add_child(node, true)


## Montoncitos de migas: un grupo por montón, para que cada uno tome la luz de su lugar.
static func add_crumbs(root: Node3D, meshes: Dictionary[String, Mesh], area: Rect2,
		clusters: int, random_seed: int) -> void:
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
		node.visibility_range_end = CRUMB_DISTANCE
		_make_dynamic(node)
		root.add_child(node, true)


# Demasiado chicos para el mapa de luz: toman la luz de las sondas.
static func _make_dynamic(node: GeometryInstance3D) -> void:
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
