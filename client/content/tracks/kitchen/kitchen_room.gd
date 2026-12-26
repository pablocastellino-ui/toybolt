extends RefCounted
## Habitación: piso de baldosas con juntas y migas, paredes, ventana y heladera.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const WEST: float = -206.0
const EAST: float = 206.0
const NORTH: float = -151.0
const SOUTH: float = 146.0
const HEIGHT: float = 110.0
const TILE_SIZE: float = 12.0


static func build(builder: TrackBuilder) -> void:
	_add_floor(builder)
	_add_crumbs(builder)
	_add_walls(builder)
	_add_window(builder)
	_add_fridge(builder)


static func _add_floor(builder: TrackBuilder) -> void:
	var size := Vector3(EAST - WEST, 4.0, SOUTH - NORTH)
	var center := Vector3((EAST + WEST) * 0.5, -2.1, (SOUTH + NORTH) * 0.5)
	builder.add_box(Transform3D(Basis.IDENTITY, center), size, Colors.GROUT)
	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var random := RandomNumberGenerator.new()
	random.seed = 11
	for column: int in ceili(size.x / TILE_SIZE):
		for row: int in ceili(size.z / TILE_SIZE):
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(
					WEST + (column + 0.5) * TILE_SIZE, -0.11, NORTH + (row + 0.5) * TILE_SIZE)))
			var base: Color = Colors.CREAM if (column + row) % 2 == 0 else Colors.TILE
			colors.append(base.darkened(random.randf_range(0.08, 0.14)))
	var tile := BoxMesh.new()
	tile.size = Vector3(TILE_SIZE - 0.5, 0.1, TILE_SIZE - 0.5)
	builder.add_multimesh(tile, transforms, colors)


static func _add_crumbs(builder: TrackBuilder) -> void:
	var transforms: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 23
	# Montoncitos: las migas caen juntas.
	for cluster: int in 90:
		var middle := Vector3(random.randf_range(WEST + 10.0, EAST - 70.0), 0.0,
				random.randf_range(-80.0, SOUTH - 10.0))
		for crumb: int in 9:
			var size: float = random.randf_range(0.15, 0.6)
			var basis := Basis.from_euler(Vector3(random.randf(), random.randf() * TAU,
					random.randf())).scaled(Vector3(size, size * 0.6, size))
			transforms.append(Transform3D(basis, middle + Vector3(random.randf_range(-3.0, 3.0),
					size * 0.2, random.randf_range(-3.0, 3.0))))
	var mesh := BoxMesh.new()
	builder.add_multimesh(mesh, transforms,
			PackedColorArray([Colors.CARDBOARD, Colors.WOOD_LIGHT, Colors.WOOD]))


static func _add_walls(builder: TrackBuilder) -> void:
	var middle := Vector3((EAST + WEST) * 0.5, HEIGHT * 0.5, (SOUTH + NORTH) * 0.5)
	var wall := Color("#CFC8BA")
	var walls: Array[Array] = [
		[Vector3(WEST - 1.0, middle.y, middle.z), Vector3(2.0, HEIGHT, SOUTH - NORTH)],
		[Vector3(EAST + 1.0, middle.y, middle.z), Vector3(2.0, HEIGHT, SOUTH - NORTH)],
		[Vector3(middle.x, middle.y, NORTH - 1.0), Vector3(EAST - WEST, HEIGHT, 2.0)],
		[Vector3(middle.x, middle.y, SOUTH + 1.0), Vector3(EAST - WEST, HEIGHT, 2.0)],
	]
	for data: Array in walls:
		var mesh: MeshInstance3D = builder.add_box(
				Transform3D(Basis.IDENTITY, data[0]), data[1], wall)
		# Sin sombra: el sol de la mañana entra como por la ventana.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Zócalo y azulejos sobre la mesada.
	var skirting := Transform3D(Basis.IDENTITY, Vector3(WEST + 0.5, 2.0, middle.z))
	builder.add_box(skirting, Vector3(1.0, 4.0, SOUTH - NORTH), Colors.WOOD, false)
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(middle.x, 2.0, SOUTH - 0.5)),
			Vector3(EAST - WEST, 4.0, 1.0), Colors.WOOD, false)
	var transforms: Array[Transform3D] = []
	for column: int in 44:
		for row: int in 3:
			transforms.append(Transform3D(Basis.IDENTITY,
					Vector3(-150.0 + column * 8.0, 40.0 + row * 4.0, NORTH + 0.2)))
	var tile := BoxMesh.new()
	tile.size = Vector3(7.6, 3.6, 0.4)
	builder.add_multimesh(tile, transforms,
			PackedColorArray([Colors.TILE, Colors.TILE.lightened(0.15), Colors.TILE]))


static func _add_window(builder: TrackBuilder) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.8, 0.9, 1.0)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var pane: MeshInstance3D = builder.add_box(Transform3D(Basis.IDENTITY,
			Vector3(EAST - 0.2, 70.0, -20.0)), Vector3(0.4, 44.0, 90.0), Color.WHITE, false)
	pane.material_override = glass
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z: float in [-65.0, -20.0, 25.0]:
		_frame(builder, Vector3(EAST - 0.6, 70.0, z),
				Vector3(1.2, 46.0, 2.0))
	for y: float in [47.0, 93.0]:
		_frame(builder, Vector3(EAST - 0.6, y, -20.0),
				Vector3(1.2, 2.0, 92.0))


# Sin sombra, como la pared: el marco no oscurece la mesada.
static func _frame(builder: TrackBuilder, center: Vector3, size: Vector3) -> void:
	var mesh: MeshInstance3D = builder.add_box(
			Transform3D(Basis.IDENTITY, center), size, Colors.CERAMIC, false)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_fridge(builder: TrackBuilder) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(190.0, 36.0, 126.0)),
			Vector3(30.0, 72.0, 34.0), Color("#D9DAD6"))
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(174.8, 46.0, 126.0)),
			Vector3(0.5, 0.6, 33.0), Colors.STEEL_DARK, false)
	for y: float in [34.0, 57.0]:
		builder.add_box(Transform3D(Basis.IDENTITY, Vector3(174.0, y, 113.0)),
				Vector3(1.2, 14.0, 1.2), Colors.STEEL, false)
