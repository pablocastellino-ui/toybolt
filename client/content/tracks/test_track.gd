extends Node3D
## Pista de prueba: genera calzada, muros, rampa y obstáculos desde la curva central.
## Usar: añadir al árbol, llamar a build() y consultar con create_world().

const HARD: SurfaceProperties = preload("res://content/tracks/surfaces/hard.tres")
const CARPET: SurfaceProperties = preload("res://content/tracks/surfaces/carpet.tres")

const HALF_WIDTH: float = 8.0
const WALL_HEIGHT: float = 5.0
const SEGMENT: float = 2.0
const RAMP_LENGTH: float = 14.0
const RAMP_HEIGHT: float = 3.0
const SPAWN_COUNT: int = 8

# Recorrido en sentido de carrera. La salida está en el origen, mirando a -Z.
const POINTS: Array[Vector3] = [
	Vector3(0, 0, 0), Vector3(0, 0, -64), Vector3(0, 0, -115), Vector3(11, 0, -145),
	Vector3(41, 1, -161), Vector3(83, 4, -164), Vector3(120, 8, -152),
	Vector3(143, 8, -124), Vector3(147, 8, -87), Vector3(147, 6, -55),
	Vector3(147, 1, -23), Vector3(147, 0, 9), Vector3(141, 0, 35),
	Vector3(125, 0, 46), Vector3(109, 0, 35), Vector3(103, 0, 9),
	Vector3(103, 0, -18), Vector3(91, 0, -43), Vector3(103, 0, -68),
	Vector3(99, 0, -95), Vector3(83, 0, -112), Vector3(59, 0, -113),
	Vector3(44, 0, -96), Vector3(41, 0, -69), Vector3(41, 0, -32),
	Vector3(41, 0, 5), Vector3(41, 0, 30), Vector3(34, 0, 52),
	Vector3(18, 0, 61), Vector3(5, 0, 51), Vector3(0, 0, 28),
]

var definition: TrackDefinition


func build() -> TrackDefinition:
	if definition != null:
		return definition
	definition = TrackDefinition.new()
	definition.curve = _create_curve()
	definition.half_width = HALF_WIDTH
	definition.corridor_half_width = HALF_WIDTH
	_build_road()
	_build_walls()
	_build_ramp(definition.closest_offset(Vector3(41, 0, -41)))
	_build_column(definition.closest_offset(Vector3(147, 6, -55)), 3.8)
	_build_arch(definition.closest_offset(Vector3(0, 0, -74)))
	_build_start_line()
	for index: int in SPAWN_COUNT:
		definition.spawns.append(_spawn(index))
	return definition


func create_world() -> SimWorld:
	return SimWorld.new(get_world_3d().space)


func _create_curve() -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	var count: int = POINTS.size()
	for index: int in count + 1:
		var tangent: Vector3 = (POINTS[(index + 1) % count]
				- POINTS[(index - 1 + count) % count]) / 6.0
		curve.add_point(POINTS[index % count], -tangent, tangent)
	return curve


# Punto a cierta distancia del inicio, desplazado hacia la derecha y hacia arriba.
func _at(offset: float, lateral: float, height: float) -> Vector3:
	var side: Vector3 = definition.direction_at(offset).cross(Vector3.UP).normalized()
	return definition.point_at(offset) + side * lateral + Vector3.UP * height


func _segment_count() -> int:
	return ceili(definition.length() / SEGMENT)


func _build_road() -> void:
	var count: int = _segment_count()
	var step: float = definition.length() / count
	var carpet_from: float = definition.closest_offset(Vector3(99, 0, -95))
	var carpet_to: float = definition.closest_offset(Vector3(44, 0, -96))
	var hard := PackedVector3Array()
	var hard_dark := PackedVector3Array()
	var carpet := PackedVector3Array()
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		var quad := PackedVector3Array()
		_add_quad(quad, _at(from, -HALF_WIDTH, 0.0), _at(to, -HALF_WIDTH, 0.0),
				_at(to, HALF_WIDTH, 0.0), _at(from, HALF_WIDTH, 0.0))
		# Los arreglos empaquetados se copian al asignarlos: se añade a cada uno.
		if from >= carpet_from and from < carpet_to:
			carpet.append_array(quad)
		elif floori(index / 4.0) % 2 == 0:
			hard.append_array(quad)
		else:
			hard_dark.append_array(quad)
	_add_body(hard, Color(0.36, 0.38, 0.42), HARD)
	_add_body(hard_dark, Color(0.31, 0.33, 0.37), HARD)
	_add_body(carpet, Color(0.55, 0.2, 0.45), CARPET)


func _build_walls() -> void:
	var count: int = _segment_count()
	var step: float = definition.length() / count
	var light := PackedVector3Array()
	var dark := PackedVector3Array()
	for index: int in count:
		var from: float = index * step
		var to: float = from + step
		var quads := PackedVector3Array()
		for side: float in [-HALF_WIDTH, HALF_WIDTH]:
			_add_quad(quads, _at(from, side, -0.5), _at(to, side, -0.5),
					_at(to, side, WALL_HEIGHT), _at(from, side, WALL_HEIGHT))
		if floori(index / 3.0) % 2 == 0:
			light.append_array(quads)
		else:
			dark.append_array(quads)
	_add_body(light, Color(0.86, 0.78, 0.62, 1.0), HARD)
	_add_body(dark, Color(0.64, 0.45, 0.3, 1.0), HARD)


# Cuña que sube y termina en un escalón: quien va lento solo cae a la calzada.
func _build_ramp(start: float) -> void:
	var faces := PackedVector3Array()
	var count: int = 7
	var step: float = RAMP_LENGTH / count
	for index: int in count:
		var from: float = start + index * step
		var low: float = RAMP_HEIGHT * index / count
		var high: float = RAMP_HEIGHT * (index + 1) / count
		_add_quad(faces, _at(from, -HALF_WIDTH, low), _at(from + step, -HALF_WIDTH, high),
				_at(from + step, HALF_WIDTH, high), _at(from, HALF_WIDTH, low))
	var end: float = start + RAMP_LENGTH
	_add_quad(faces, _at(end, -HALF_WIDTH, 0.0), _at(end, HALF_WIDTH, 0.0),
			_at(end, HALF_WIDTH, RAMP_HEIGHT), _at(end, -HALF_WIDTH, RAMP_HEIGHT))
	_add_body(faces, Color(0.95, 0.62, 0.15), HARD)


func _build_column(offset: float, lateral: float) -> void:
	_add_box(_at(offset, lateral, 10.0), definition.direction_at(offset),
			Vector3(2.0, 22.0, 2.0), Color(0.2, 0.7, 0.55))


func _build_arch(offset: float) -> void:
	var forward: Vector3 = definition.direction_at(offset)
	for lateral: float in [-7.3, 7.3]:
		_add_box(_at(offset, lateral, 6.0), forward, Vector3(1.2, 12.0, 1.2),
				Color(0.85, 0.25, 0.25))
	_add_box(_at(offset, 0.0, 12.6), forward, Vector3(15.8, 1.6, 1.6), Color(0.85, 0.25, 0.25))


func _build_start_line() -> void:
	var line := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(HALF_WIDTH * 2.0, 0.02, 1.2)
	mesh.material = _material(Color.WHITE)
	line.mesh = mesh
	line.position = Vector3(0, 0.02, 0)
	add_child(line)


# Grilla de dos columnas detrás de la línea de salida.
func _spawn(index: int) -> Transform3D:
	var offset: float = definition.length() - 4.0 - floori(index / 2.0) * 5.0
	var forward: Vector3 = definition.direction_at(offset)
	var origin: Vector3 = _at(offset, -2.5 if index % 2 == 0 else 2.5, 0.0)
	return Transform3D(Basis.looking_at(forward, Vector3.UP), origin)


static func _add_quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3) -> void:
	faces.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _add_body(faces: PackedVector3Array, color: Color, surface: SurfaceProperties) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for vertex: Vector3 in faces:
		tool.add_vertex(vertex)
	tool.generate_normals()
	var material: StandardMaterial3D = _material(color)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	_add_static(shape, mesh, Transform3D.IDENTITY, surface)


func _add_box(center: Vector3, forward: Vector3, size: Vector3, color: Color) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	_add_static(shape, mesh, Transform3D(Basis.looking_at(flat, Vector3.UP), center), HARD)


func _add_static(shape: Shape3D, mesh: MeshInstance3D, placement: Transform3D,
		surface: SurfaceProperties) -> void:
	var body := StaticBody3D.new()
	body.transform = placement
	body.set_meta(SimWorld.SURFACE_META, surface)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.add_child(mesh)
	add_child(body)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material
