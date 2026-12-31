extends "res://presentation/toy_model.gd"
## Auto: carrocería, vidrio y una rueda que sirve para las cuatro.
## El .glb está a escala die-cast (1 m de largo, origen en el suelo); acá vuelve a las unidades
## del juego, donde el origen es el centro del vehículo.

const GROUND: float = -1.15

## Mallas de cada auto en unidades del juego: se convierten la primera vez.
static var _game_meshes: Dictionary[String, Dictionary] = {}

var wheel_radius: float = 0.36
## Centro de cada rueda respecto del centro del vehículo, en valor absoluto.
var wheel_offset: Vector2 = Vector2(0.66, 1.0)
## Suspensión: con más de 1 la carrocería se inclina más.
var softness: float = 1.0


## length: largo de la carrocería en unidades del juego.
func _setup_car(paint: ToyPalette.Paint, name: String, length: float) -> void:
	_setup(paint, name)
	if not _game_meshes.has(name):
		var center := Vector3(0.0, GROUND, 0.0)
		var meshes: Dictionary[StringName, Mesh] = {
			&"Body": _to_game(_meshes[&"Body"], length, center),
			&"Glass": _to_game(_meshes[&"Glass"], length, center),
			&"Wheel": _to_game(_meshes[&"Wheel_FR"], length, Vector3.ZERO),
		}
		_game_meshes[name] = meshes
	_meshes = _game_meshes[name].duplicate()


## Cuánto sobresale la cara exterior de la rueda respecto de su centro.
func wheel_face() -> float:
	return (_meshes[&"Wheel"] as Mesh).get_aabb().end.x


## El lado exterior mira a +X; la izquierda la muestra girada.
func wheel(left: bool) -> MeshInstance3D:
	var instance: MeshInstance3D = _instance(&"Wheel", _moving_material)
	if left:
		instance.rotation.y = PI
	return instance


## Copia la malla con sus niveles de detalle.
static func _to_game(mesh: Mesh, scale: float, offset: Vector3) -> Mesh:
	var source: ImporterMesh = ImporterMesh.from_mesh(mesh)
	var result := ImporterMesh.new()
	for surface: int in source.get_surface_count():
		var arrays: Array = source.get_surface_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for index: int in points.size():
			points[index] = points[index] * scale + offset
		arrays[Mesh.ARRAY_VERTEX] = points
		var levels: Dictionary = {}
		for level: int in source.get_surface_lod_count(surface):
			levels[source.get_surface_lod_size(surface, level) * scale] = \
					source.get_surface_lod_indices(surface, level)
		result.add_surface(source.get_surface_primitive_type(surface), arrays, [], levels,
				source.get_surface_material(surface), source.get_surface_name(surface),
				source.get_surface_format(surface))
	return result.get_mesh()
