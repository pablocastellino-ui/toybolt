extends RefCounted
## Techo de la Cocina con molduras y plafón. Es solo visual: sin colisión, sombra ni luz
## horneada, para que el relleno del horneado siga entrando desde arriba. Su claridad va por
## vértice: más clara junto a la ventana y al plafón, más oscura en los rincones.

const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")

const LAMP: Vector2 = Vector2(0.0, -40.0)
const LAMP_RADIUS: float = 26.0
## Apenas sobre el umbral del resplandor, como la ventana.
const LAMP_ENERGY: float = 1.3
const LAMP_COLOR: Color = Color(1.0, 0.9, 0.76)
const PAINT: Color = Color("#E3DCCF")
const WINDOW: Vector2 = Vector2(340.0, -40.0)
const CELL: float = 20.0
## Perfil de la moldura contra la pared: (distancia a la pared, bajada desde el techo, claridad).
const CROWN: Array[Vector3] = [
	Vector3(12.0, 0.0, 0.8), Vector3(12.0, 1.6, 0.62), Vector3(10.0, 1.6, 1.05),
	Vector3(8.0, 3.2, 1.0), Vector3(5.0, 5.0, 0.9), Vector3(3.0, 8.0, 0.8),
	Vector3(3.0, 10.0, 1.08), Vector3(0.0, 10.0, 0.6),
]
## Recuadro del cielorraso: distancia a la pared y mismo formato de perfil.
const PANEL_INSET: float = 60.0
const PANEL: Array[Vector3] = [
	Vector3(5.0, 0.0, 0.8), Vector3(5.0, 1.2, 0.65), Vector3(3.6, 1.8, 1.06),
	Vector3(1.4, 1.8, 1.06), Vector3(0.0, 1.2, 0.9), Vector3(0.0, 0.0, 0.7),
]


static func add(baked: Node3D) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_plane(tool)
	_add_molding(tool, 0.0, CROWN)
	_add_molding(tool, PANEL_INSET, PANEL)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_node(baked, tool.commit(), paint, Vector3.ZERO, "Techo")
	_add_lamp(baked)


static func _add_plane(tool: SurfaceTool) -> void:
	var columns: int = ceili((Room.EAST - Room.WEST) / CELL)
	var rows: int = ceili((Room.SOUTH - Room.NORTH) / CELL)
	for column: int in columns:
		for row: int in rows:
			var x: float = Room.WEST + column * CELL
			var z: float = Room.NORTH + row * CELL
			_quad(tool, [Vector3(x, Room.HEIGHT, z), Vector3(x + CELL, Room.HEIGHT, z),
					Vector3(x + CELL, Room.HEIGHT, z + CELL), Vector3(x, Room.HEIGHT, z + CELL)],
					[1.0, 1.0, 1.0, 1.0])


# Recorre el rectángulo del ambiente, a `inset` de la pared, con las esquinas a inglete.
static func _add_molding(tool: SurfaceTool, inset: float, profile: Array[Vector3]) -> void:
	for index: int in profile.size() - 1:
		var near: Array[Vector3] = _ring(inset, profile[index])
		var far: Array[Vector3] = _ring(inset, profile[index + 1])
		var shade: float = (profile[index].z + profile[index + 1].z) * 0.5
		for side: int in 4:
			var next: int = (side + 1) % 4
			# En tramos cortos: la claridad cambia a lo largo de la pared.
			const PARTS: int = 24
			for part: int in PARTS:
				var from: float = float(part) / PARTS
				var to: float = float(part + 1) / PARTS
				_quad(tool, [near[side].lerp(near[next], from), near[side].lerp(near[next], to),
						far[side].lerp(far[next], to), far[side].lerp(far[next], from)],
						[shade, shade, shade, shade])


static func _ring(inset: float, point: Vector3) -> Array[Vector3]:
	var gap: float = inset + point.x
	var y: float = Room.HEIGHT - point.y
	return [Vector3(Room.WEST + gap, y, Room.NORTH + gap),
			Vector3(Room.EAST - gap, y, Room.NORTH + gap),
			Vector3(Room.EAST - gap, y, Room.SOUTH - gap),
			Vector3(Room.WEST + gap, y, Room.SOUTH - gap)]


static func _quad(tool: SurfaceTool, corners: Array[Vector3], shades: Array[float]) -> void:
	for index: int in [0, 1, 2, 0, 2, 3]:
		var corner: Vector3 = corners[index]
		var light: float = _light(Vector2(corner.x, corner.z)) * shades[index]
		var color: Color = PAINT.srgb_to_linear() * light
		color.a = 1.0
		tool.set_color(color)
		tool.set_normal(Vector3.DOWN)
		tool.add_vertex(corner)


static func _light(spot: Vector2) -> float:
	var wall: float = minf(minf(spot.x - Room.WEST, Room.EAST - spot.x),
			minf(spot.y - Room.NORTH, Room.SOUTH - spot.y))
	return (0.56 + 0.3 * exp(-spot.distance_to(WINDOW) / 170.0)
			+ 0.28 * exp(-spot.distance_to(LAMP) / 70.0)) \
			* lerpf(0.78, 1.0, smoothstep(0.0, 45.0, wall))


static func _add_lamp(baked: Node3D) -> void:
	var base := CylinderMesh.new()
	base.top_radius = LAMP_RADIUS + 3.0
	base.bottom_radius = LAMP_RADIUS + 2.0
	base.height = 3.0
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Colors.STEEL
	metal.metallic = 1.0
	metal.roughness = 0.35
	_add_node(baked, base, metal, Vector3(LAMP.x, Room.HEIGHT - 1.5, LAMP.y), "PlafonBase")
	var globe := SphereMesh.new()
	globe.radius = LAMP_RADIUS
	globe.height = 16.0
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color.BLACK
	glass.emission_enabled = true
	glass.emission = LAMP_COLOR
	glass.emission_energy_multiplier = LAMP_ENERGY
	_add_node(baked, globe, glass, Vector3(LAMP.x, Room.HEIGHT - 3.0, LAMP.y), "Plafon")


static func _add_node(baked: Node3D, mesh: Mesh, material: Material, spot: Vector3,
		label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = spot
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	baked.add_child(node, true)
