extends Node3D
## Base de las pistas: curva central, calzada, colisiones, primitivas, cápsulas y salidas.
## Usar: añadir al árbol, llamar a build() y consultar con create_world().

const HARD: SurfaceProperties = preload("res://content/tracks/surfaces/hard.tres")
const CARPET: SurfaceProperties = preload("res://content/tracks/surfaces/carpet.tres")

const SEGMENT: float = 2.0
const SPAWN_COUNT: int = 8
## Alturas de las cápsulas sobre la curva: para autos y para aviones.
const CAPSULE_HEIGHTS: Array[float] = [1.2, 8.0]

var definition: TrackDefinition

var _materials: Dictionary = {}


func build() -> TrackDefinition:
	if definition != null:
		return definition
	definition = TrackDefinition.new()
	_populate()
	return definition


func create_world() -> SimWorld:
	return SimWorld.new(get_world_3d().space)


## Cada pista arma aquí la curva, la geometría y los puntos de carrera.
func _populate() -> void:
	pass


## Curva cerrada suave que pasa por los puntos, en orden de carrera.
static func curve_through(points: Array[Vector3]) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	var count: int = points.size()
	for index: int in count + 1:
		var tangent: Vector3 = (points[(index + 1) % count]
				- points[(index - 1 + count) % count]) / 6.0
		curve.add_point(points[index % count], -tangent, tangent)
	return curve


## Punto a cierta distancia del inicio, desplazado hacia la derecha y hacia arriba.
func at(offset: float, lateral: float, height: float) -> Vector3:
	var side: Vector3 = definition.side_at(offset)
	return definition.point_at(offset) + side * lateral + Vector3.UP * height


## Orientación horizontal de la pista en una distancia; -Z local mira hacia adelante.
func heading_at(offset: float) -> Basis:
	var forward: Vector3 = definition.direction_at(offset)
	return Basis.looking_at(Vector3(forward.x, 0.0, forward.z).normalized(), Vector3.UP)


func segment_count() -> int:
	return ceili(definition.length() / SEGMENT)


## Puntos de control y filas de cápsulas, como fracciones de la vuelta.
func place_race_points(checkpoints: Array[float], rows: Array[float], repairs: Array[float],
		lanes: Array[float]) -> void:
	definition.prepare()
	var length: float = definition.length()
	definition.checkpoints = PackedFloat32Array()
	for fraction: float in checkpoints:
		definition.checkpoints.append(fraction * length)
	for height: float in CAPSULE_HEIGHTS:
		for fraction: float in rows:
			for lateral: float in lanes:
				definition.capsules.append(CapsuleSpot.new(at(fraction * length, lateral, height)))
		for fraction: float in repairs:
			definition.capsules.append(CapsuleSpot.new(
					at(fraction * length, 0.0, height), CapsuleSpot.Type.REPAIR))


## Grilla de dos columnas detrás de la línea de salida.
func place_spawns() -> void:
	for index: int in SPAWN_COUNT:
		var offset: float = definition.length() - 4.0 - floori(index / 2.0) * 5.0
		var forward: Vector3 = definition.direction_at(offset)
		var origin: Vector3 = at(offset, -2.5 if index % 2 == 0 else 2.5, 0.0)
		definition.spawns.append(Transform3D(Basis.looking_at(forward, Vector3.UP), origin))


## Cuña que sube y termina en un escalón: quien va lento solo cae a la calzada.
func add_ramp(start: float, half_width: float, length: float, height: float,
		color: Color) -> void:
	var faces := PackedVector3Array()
	var count: int = 7
	var step: float = length / count
	for index: int in count:
		var from: float = start + index * step
		var low: float = height * index / count
		var high: float = height * (index + 1) / count
		add_quad(faces, at(from, -half_width, low), at(from + step, -half_width, high),
				at(from + step, half_width, high), at(from, half_width, low))
	var end: float = start + length
	add_quad(faces, at(end, -half_width, 0.0), at(end, half_width, 0.0),
			at(end, half_width, height), at(end, -half_width, height))
	add_body(faces, color, HARD)


static func add_quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3) -> void:
	faces.append_array(PackedVector3Array([a, b, c, a, c, d]))


## Malla de triángulos con colisión.
func add_body(faces: PackedVector3Array, color: Color, surface: SurfaceProperties) -> void:
	add_collision(faces, surface)
	add_faces(faces, color)


## Colisión sin nada visible.
func add_collision(faces: PackedVector3Array, surface: SurfaceProperties = HARD) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_add_static(shape, Transform3D.IDENTITY, surface)


## Malla de triángulos solo visible, con caras planas.
func add_faces(faces: PackedVector3Array, color: Color) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for vertex: Vector3 in faces:
		tool.add_vertex(vertex)
	tool.generate_normals()
	var material: StandardMaterial3D = material_for(color).duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	add_child(mesh)
	return mesh


func add_box(placement: Transform3D, size: Vector3, color: Color, solid: bool = true,
		surface: SurfaceProperties = HARD) -> MeshInstance3D:
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_add_static(shape, placement, surface)
	var box := BoxMesh.new()
	box.size = size
	return add_mesh(box, placement, color)


## Cilindro de eje vertical; con top_radius distinto del inferior queda cónico.
func add_cylinder(center: Vector3, radius: float, height: float, color: Color,
		solid: bool = true, top_radius: float = -1.0) -> MeshInstance3D:
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = maxf(radius, top_radius)
		shape.height = height
		_add_static(shape, Transform3D(Basis.IDENTITY, center), HARD)
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 28
	mesh.rings = 1
	return add_mesh(mesh, Transform3D(Basis.IDENTITY, center), color)


func add_torus(center: Vector3, inner: float, outer: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 32
	mesh.ring_segments = 8
	return add_mesh(mesh, Transform3D(Basis.IDENTITY, center), color)


func add_mesh(mesh: PrimitiveMesh, placement: Transform3D, color: Color) -> MeshInstance3D:
	mesh.material = material_for(color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = placement
	add_child(instance)
	return instance


## Geometría repetida en una sola llamada de dibujo; cada copia con su color.
func add_multimesh(mesh: PrimitiveMesh, transforms: Array[Transform3D],
		colors: PackedColorArray) -> void:
	var material: StandardMaterial3D = material_for(Color.WHITE).duplicate()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index: int in transforms.size():
		multi.set_instance_transform(index, transforms[index])
		multi.set_instance_color(index, colors[index % colors.size()])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func material_for(color: Color, roughness: float = 0.8,
		metallic: float = 0.0) -> StandardMaterial3D:
	var key: Array = [color, roughness, metallic]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = roughness
		material.metallic = metallic
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[key] = material
	return _materials[key]


func _add_static(shape: Shape3D, placement: Transform3D, surface: SurfaceProperties) -> void:
	var body := StaticBody3D.new()
	body.transform = placement
	body.set_meta(SimWorld.SURFACE_META, surface)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## Luz y ambiente; las pistas sin iluminación propia usan una neutra.
func add_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.62, 0.72, 0.8)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	environment.ambient_light_energy = 0.55
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)
