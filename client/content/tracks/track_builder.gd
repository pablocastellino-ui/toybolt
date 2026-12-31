extends Node3D
## Base de las pistas: curva central, calzada, colisiones, primitivas, cápsulas y salidas.
## Usar: añadir al árbol, llamar a build() y consultar con create_world().

const HARD: SurfaceProperties = preload("res://content/tracks/surfaces/hard.tres")
const CARPET: SurfaceProperties = preload("res://content/tracks/surfaces/carpet.tres")
const RAMP: SurfaceProperties = preload("res://content/tracks/surfaces/ramp.tres")
const TerrainLayout: GDScript = preload("res://content/tracks/terrain_layout.gd")

const SEGMENT: float = 2.0
## La escena horneada reemplaza esta malla por un modelo de Blender.
const MODELED: StringName = &"modeled"
const SPAWN_COUNT: int = 16
const CHECKPOINT_SPACING: float = 180.0
## Capa visual 18: el agua y lo que queda debajo. La cámara del reflejo no la ve.
const NO_REFLECTION_LAYER: int = 1 << 17
## Capa de dibujo 19: lo que capturan las sondas de reflejo de la Cocina.
const REFLECTION_PROBE_LAYER: int = 1 << 18
## Energía de las lámparas encendidas (supera el umbral del resplandor).
const GLOW_ENERGY: float = 3.0
## Alturas de las cápsulas sobre la curva: la primera para autos y el resto para los
## niveles de vuelo.
const CAPSULE_HEIGHTS: Array[float] = [1.2, 7.0, 14.0, 22.0]
## Separación entre filas y entre columnas de la grilla.
const SPAWN_ROW: float = 6.0
const SPAWN_LANE: float = 3.5
## Las formas macizas bajan apenas de la curva: en el pie de un arco no quedan planas.
const SOLID_DEPTH: float = 0.02

var definition: TrackDefinition

var _materials: Dictionary = {}
## Colisiones del terreno de la carrera en curso.
var _terrain: Node3D


func build() -> TrackDefinition:
	if definition != null:
		return definition
	definition = TrackDefinition.new()
	_populate()
	return definition


func create_world() -> SimWorld:
	return SimWorld.new(get_world_3d().space)


## Rampas y saltos ("at", "length", "half", "lateral"...; ver RAMPS en kitchen_road.gd).
func ramps() -> Array[Dictionary]:
	return []


## Sortea el terreno sorpresa de una carrera y lo pone; devuelve la lista. Lo llama quien la
## organiza, antes de crear la RaceSimulation. Los demás reciben la lista y usan
## set_terrain().
func place_terrain(config: RaceConfig) -> Array[TerrainPiece]:
	set_terrain([], false)
	if not config.terrain:
		return []
	var spans: Array[Vector2] = []
	for ramp: Dictionary in ramps():
		spans.append(Vector2(definition.closest_offset(ramp["at"]), ramp_span(ramp)))
	# Solo los autos lo sienten: en carreras de aviones o naves se ve sin colisión.
	var ground: bool = config.participants.any(func(participant: RaceParticipant) -> bool:
		return participant.category == VehicleState.Category.GROUND)
	var pieces: Array[TerrainPiece] = TerrainLayout.generate(definition, create_world(), spans,
			is_elevated, config.race_seed, ground)
	set_terrain(pieces, ground)
	return pieces


## Reemplaza el terreno anterior. Las colisiones salen del espacio físico en el acto.
func set_terrain(pieces: Array[TerrainPiece], solid: bool) -> void:
	if _terrain != null:
		_terrain.free()
		_terrain = null
	var loose: Array[MovableSpot] = []
	if solid:
		loose = TerrainLayout.loose(pieces, definition.environment)
	definition.set_terrain(pieces, loose)
	if solid and not pieces.is_empty():
		_terrain = TerrainLayout.create_bodies(pieces)
		add_child(_terrain)


## Si la calzada tiene estructura propia en ese punto (puentes).
func is_elevated(_offset: float) -> bool:
	return false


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


## Puntos de control, como fracciones de la vuelta.
func place_checkpoints(checkpoints: Array[float]) -> void:
	definition.prepare()
	definition.checkpoints = PackedFloat32Array()
	for fraction: float in checkpoints:
		definition.checkpoints.append(fraction * definition.length())


## Puntos de control cada tantas unidades, sin caer sobre un salto ni en su recepción.
func spread_checkpoints(spacing: float = CHECKPOINT_SPACING) -> void:
	var length: float = definition.length()
	var count: int = roundi(length / spacing)
	var fractions: Array[float] = []
	for index: int in count:
		var offset: float = length * index / count
		for jump: Dictionary in ramps():
			var start: float = definition.closest_offset(jump["at"])
			var past: float = definition.offset_delta(start, offset)
			if past > -12.0 and past < ramp_span(jump) + 30.0:
				offset = fposmod(start + ramp_span(jump) + 30.0, length)
		fractions.append(offset / length)
	place_checkpoints(fractions)


## Grilla de dos columnas detrás de la línea de salida.
func place_spawns() -> void:
	for index: int in SPAWN_COUNT:
		var offset: float = definition.length() - 4.0 - floori(index / 2.0) * SPAWN_ROW
		var forward: Vector3 = definition.direction_at(offset)
		var origin: Vector3 = at(offset, -SPAWN_LANE if index % 2 == 0 else SPAWN_LANE, 0.0)
		definition.spawns.append(Transform3D(Basis.looking_at(forward, Vector3.UP), origin))


## Cuña que sube y termina en un escalón: quien va lento solo cae a la calzada.
## lateral corre la rampa hacia un costado (media calzada).
func add_ramp(start: float, half_width: float, length: float, height: float,
		color: Color, lateral: float = 0.0) -> void:
	var faces := PackedVector3Array()
	var left: float = lateral - half_width
	var right: float = lateral + half_width
	var count: int = 7
	var step: float = length / count
	var body: StaticBody3D = _add_body_node(RAMP)
	for index: int in count:
		var from: float = start + index * step
		var low: float = height * index / count
		var high: float = height * (index + 1) / count
		add_quad(faces, at(from, left, low), at(from + step, left, high),
				at(from + step, right, high), at(from, right, low))
		_add_prism(body, PackedVector3Array([at(from, left, low), at(from + step, left, high),
				at(from + step, right, high), at(from, right, low)]),
				PackedFloat32Array([low, high, high, low]))
	var end: float = start + length
	add_quad(faces, at(end, left, 0.0), at(end, right, 0.0),
			at(end, right, height), at(end, left, height))
	add_faces(faces, color)


## Largo total de una rampa; un salto incluye el hueco y la recepción.
static func ramp_span(ramp: Dictionary) -> float:
	return float(ramp["length"]) * 2.0 + float(ramp["gap"]) if ramp.has("gap") \
			else float(ramp["length"])


## Perfil de un salto (distancia desde el pie, altura): salida, hueco y recepción. Salida y
## recepción son arcos tangentes al suelo, sin quiebre en el pie. En el hueco se pisa el
## objeto que se salta, y de ahí una nariz sube a la recepción: quien cae sigue viaje.
static func jump_profile(ramp: Dictionary) -> Array[PackedVector2Array]:
	var length: float = ramp["length"]
	var height: float = ramp["height"]
	var gap: float = ramp["gap"]
	var radius: float = (length * length + height * height) / (2.0 * height)
	var count: int = ceili(length / SEGMENT)
	var launch := PackedVector2Array()
	var landing := PackedVector2Array()
	for index: int in count + 1:
		var along: float = length * index / count
		launch.append(Vector2(along, radius - sqrt(radius * radius - along * along)))
	for index: int in range(count, -1, -1):
		landing.append(Vector2(length * 2.0 + gap - launch[index].x, launch[index].y))
	var middle := PackedVector2Array([Vector2(length, ramp["bottom"]),
			Vector2(length + gap - float(ramp["rise"]), ramp["bottom"]),
			Vector2(length + gap, height)])
	return [launch, middle, landing]


## Salto a todo el ancho: dos arcos y el objeto del hueco. Ver jump_profile(). Son prismas
## macizos: sin micro-relieves de triángulos y sin hueco donde quede algo metido.
func add_jump(start: float, ramp: Dictionary, color: Color) -> void:
	var half: float = ramp["half"]
	var parts: Array[PackedVector2Array] = jump_profile(ramp)
	var body: StaticBody3D = _add_body_node(RAMP)
	for part: PackedVector2Array in parts:
		var faces := PackedVector3Array()
		for index: int in part.size() - 1:
			var near: Vector2 = part[index]
			var far: Vector2 = part[index + 1]
			add_quad(faces, at(start + near.x, -half, near.y), at(start + far.x, -half, far.y),
					at(start + far.x, half, far.y), at(start + near.x, half, near.y))
			_add_prism(body, PackedVector3Array([at(start + near.x, -half, near.y),
					at(start + far.x, -half, far.y), at(start + far.x, half, far.y),
					at(start + near.x, half, near.y)]),
					PackedFloat32Array([near.y, far.y, far.y, near.y]))
		add_faces(faces, color).set_meta(MODELED, true)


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


## Superficie encendida: emite su color sin reflejar luz. No ilumina ni da sombra.
func add_glow(mesh: PrimitiveMesh, placement: Transform3D, color: Color) -> void:
	var instance: MeshInstance3D = add_mesh(mesh, placement, color)
	instance.material_override = emissive(color, GLOW_ENERGY)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Material que solo emite: lo que no recibe sombreado no cuenta para el resplandor.
static func emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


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


## Caja con colisión y sin nada visible.
func add_solid_box(placement: Transform3D, size: Vector3,
		surface: SurfaceProperties = HARD) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_static(shape, placement, surface)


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
	_add_shape(_add_body_node(surface, placement), shape)


# El lugar se fija antes de entrar al árbol: después, las consultas lo verían tarde.
func _add_body_node(surface: SurfaceProperties,
		placement: Transform3D = Transform3D.IDENTITY) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = placement
	body.set_meta(SimWorld.SURFACE_META, surface)
	add_child(body)
	return body


func _add_shape(body: StaticBody3D, shape: Shape3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)


# Prisma vertical bajo un cuadrilátero de rodar (mismo orden que add_quad) con la altura de
# cada esquina sobre la curva. Si las cuatro no están en un plano, va uno por triángulo:
# el casco de las cuatro cambiaría la superficie.
func _add_prism(body: StaticBody3D, top: PackedVector3Array, heights: PackedFloat32Array) -> void:
	var flat: bool = absf(Plane(top[0], top[1], top[2]).distance_to(top[3])) < 0.001
	var groups: Array[PackedInt32Array] = [PackedInt32Array([0, 1, 2, 3])]
	if not flat:
		groups = [PackedInt32Array([0, 1, 2]), PackedInt32Array([0, 2, 3])]
	for corners: PackedInt32Array in groups:
		var points := PackedVector3Array()
		for corner: int in corners:
			points.append(top[corner])
			points.append(top[corner] + Vector3.DOWN * (heights[corner] + SOLID_DEPTH))
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		_add_shape(body, shape)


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
