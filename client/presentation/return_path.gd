extends MeshInstance3D
## Camino virtual de regreso (RF-95): cinta rosa desde el vehículo del jugador hasta donde debe
## volver a la pista, con una baliza en el destino. Solo se ve fuera de la pista.

const PathShader: Shader = preload("res://presentation/return_path.gdshader")

const HALF_WIDTH: float = 2.2
const LIFT: float = 0.14
## Separación entre puntos de la cinta.
const STEP: float = 2.0
const MAX_POINTS: int = 160
## La cinta empieza delante del vehículo, para no taparlo.
const START_GAP: float = 4.0
## Cuánto más adelante se vuelve si no hubo atajo.
const REJOIN_AHEAD: float = 40.0
## El trazado se rehace cada tanto; el comienzo sigue al vehículo en cada cuadro.
const ROUTE_SECONDS: float = 0.25
## Desvíos laterales que se prueban para rodear lo que corta el paso.
const BENDS: Array[float] = [0.0, 12.0, -12.0, 24.0, -24.0, 40.0, -40.0]
const PROBE_RADIUS: float = 1.4
const PROBE_PARTS: int = 8
const BEACON_HEIGHT: float = 14.0
const BEACON_RADIUS: float = 1.1
## Un avión ve la cinta un poco por debajo de su altura.
const PLANE_DROP: float = 1.6
## Altura hasta la que una nave va a ras del suelo.
const SHIP_LOW: float = 4.0

var _track: TrackDefinition
var _world: SimWorld
var _mesh: ImmediateMesh = ImmediateMesh.new()
var _beacon: MeshInstance3D = MeshInstance3D.new()
var _bend: Vector3 = Vector3.ZERO
var _left: float = 0.0


func setup(track: TrackDefinition, world: SimWorld) -> void:
	_track = track
	_world = world


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	var material := ShaderMaterial.new()
	material.shader = PathShader
	# Encima de la guía de la pista, debajo del humo.
	material.render_priority = -5
	material_override = material
	_beacon.mesh = _beacon_mesh()
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)
	visible = false


## Distancia sobre la curva a la que debe volver; -1 si no hace falta mostrar nada.
static func target_offset(vehicle: VehicleState, track: TrackDefinition) -> float:
	if not vehicle.is_active():
		return -1.0
	if vehicle.must_return:
		return vehicle.exit_offset
	if vehicle.checkpoint_missed:
		return fposmod(track.checkpoints[vehicle.checkpoints_passed
				% track.checkpoints.size()] - 10.0, track.length())
	# Los aviones usan todo el corredor: alejarse del eje no es salirse.
	if vehicle.exit_offset >= 0.0 and vehicle.category != VehicleState.Category.AIR:
		return fposmod(vehicle.track_offset + REJOIN_AHEAD, track.length())
	return -1.0


## at es la posición con que se dibuja el vehículo.
func update(vehicle: VehicleState, at: Vector3, delta: float) -> void:
	var offset: float = target_offset(vehicle, _track)
	var shown: bool = visible
	visible = offset >= 0.0
	if not visible:
		return
	# Una nave a ras del suelo usa la flecha sobre el piso, como los autos.
	var air: bool = vehicle.category == VehicleState.Category.AIR \
			or vehicle.category == VehicleState.Category.SPACE \
			and vehicle.flight_height > SHIP_LOW
	var target: Vector3 = _track.point_at(offset)
	if air:
		target.y += clampf(at.y - _track.point_at(vehicle.track_offset).y,
				_track.corridor_min_height, _track.corridor_max_height)
	_left -= delta
	if _left <= 0.0 or not shown:
		_left = ROUTE_SECONDS
		_bend = _free_bend(at, target)
	_beacon.position = target
	_draw(_points(at, target, air))


# Curva con un solo control: recta, o corrida hacia el costado libre.
func _along(from: Vector3, to: Vector3, bend: Vector3, weight: float) -> Vector3:
	var control: Vector3 = (from + to) * 0.5 + bend
	return from.lerp(control, weight).lerp(control.lerp(to, weight), weight)


func _free_bend(from: Vector3, to: Vector3) -> Vector3:
	var side: Vector3 = (to - from).cross(Vector3.UP).normalized()
	var lift: Vector3 = Vector3.UP * PROBE_RADIUS
	for amount: float in BENDS:
		# El control de la curva se corre el doble de lo que se aparta su mitad.
		var bend: Vector3 = side * amount * 2.0
		var clear: bool = true
		var previous: Vector3 = from + lift
		for part: int in range(1, PROBE_PARTS + 1):
			var next: Vector3 = _along(from, to, bend, float(part) / PROBE_PARTS) + lift
			var hit: SimHit = _world.sweep_sphere(previous, next - previous, PROBE_RADIUS)
			# Una pendiente que se puede subir no corta el paso.
			if hit.hit and hit.normal.y < VehicleMotion.FLOOR_NORMAL_Y:
				clear = false
				break
			previous = next
		if clear:
			return bend
	return Vector3.ZERO


func _points(from: Vector3, to: Vector3, air: bool) -> PackedVector3Array:
	var points := PackedVector3Array()
	var length: float = from.distance_to(to)
	var count: int = clampi(ceili(length / STEP), 2, MAX_POINTS)
	for index: int in count + 1:
		var point: Vector3 = _along(from, to, _bend, float(index) / count)
		if air:
			point.y -= PLANE_DROP
		else:
			var ground: SimHit = _world.raycast(point + Vector3.UP * 3.0,
					point + Vector3.DOWN * 12.0)
			if ground.hit:
				point = ground.position
			point.y += LIFT
		if points.is_empty() or points[-1].distance_squared_to(point) > 0.01:
			points.append(point)
	return points


func _draw(points: PackedVector3Array) -> void:
	_mesh.clear_surfaces()
	if points.size() < 2:
		return
	var total: float = 0.0
	for index: int in range(1, points.size()):
		total += points[index - 1].distance_to(points[index])
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var walked: float = 0.0
	for index: int in points.size():
		if index > 0:
			walked += points[index - 1].distance_to(points[index])
		var ahead: Vector3 = points[mini(index + 1, points.size() - 1)] \
				- points[maxi(index - 1, 0)]
		var side: Vector3 = Vector3(ahead.x, 0.0, ahead.z).cross(Vector3.UP).normalized()
		var alpha: float = clampf((walked - START_GAP) / 4.0, 0.0, 1.0)
		for edge: float in [-1.0, 1.0]:
			_mesh.surface_set_color(Color(1, 1, 1, alpha))
			_mesh.surface_set_uv(Vector2(edge, total - walked))
			_mesh.surface_add_vertex(points[index] + side * edge * HALF_WIDTH)
	_mesh.surface_end()


# Columna de luz que se apaga hacia arriba: se ve de lejos y detrás de objetos bajos.
func _beacon_mesh() -> ArrayMesh:
	const SIDES: int = 20
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in SIDES:
		var corners: Array[Vector3] = []
		for step: int in [index, index + 1]:
			var turn: float = TAU * step / SIDES
			corners.append(Vector3(cos(turn), 0.0, sin(turn)) * BEACON_RADIUS)
		var top: Vector3 = Vector3.UP * BEACON_HEIGHT
		for corner: Vector3 in [corners[0], corners[1], corners[1] + top, corners[0],
				corners[1] + top, corners[0] + top]:
			tool.set_color(Color(1.0, 0.18, 0.62, 0.55 * (1.0 - corner.y / BEACON_HEIGHT)))
			tool.add_vertex(corner)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	tool.set_material(material)
	return tool.commit()
