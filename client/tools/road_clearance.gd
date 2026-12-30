extends RefCounted
## Busca decoración dentro de la calzada: tapa la vista y se atraviesa, porque lo visual no
## tiene colisión propia. Lo usan el horneado y las pruebas.

## Bajo LOW son juntas y piedras chatas; sobre HIGH ya no pasa ningún vehículo ni la cámara.
const LOW: float = 0.6
const HIGH: float = 16.0
const STEP: float = 2.0
## Distancia entre los puntos que se miran sobre cada triángulo.
const GRAIN: float = 3.0
const CELL: float = 12.0

var _half: float
var _points: PackedVector3Array = PackedVector3Array()
var _sides: PackedVector3Array = PackedVector3Array()
## Muestras del eje que alcanzan a cada celda en planta.
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(track: TrackDefinition) -> void:
	_half = track.half_width
	var offset: float = 0.0
	while offset < track.length():
		_points.append(track.point_at(offset))
		_sides.append(track.side_at(offset))
		var point: Vector3 = _points[-1]
		for x: int in range(floori((point.x - _half) / CELL), floori((point.x + _half) / CELL) + 1):
			for z: int in range(floori((point.z - _half) / CELL),
					floori((point.z + _half) / CELL) + 1):
				var cell := Vector2i(x, z)
				var list: PackedInt32Array = _cells.get(cell, PackedInt32Array())
				list.append(_points.size() - 1)
				_cells[cell] = list
		offset += STEP


## Cuánto se mete la malla en la calzada desde el borde, en unidades. 0 si no la pisa.
func intrusion(mesh: Mesh, placement: Transform3D) -> float:
	var box: AABB = placement * mesh.get_aabb()
	var reached: bool = false
	for point: Vector3 in _points:
		if box.end.y > point.y + LOW and box.position.y < point.y + HIGH \
				and point.x > box.position.x - _half and point.x < box.end.x + _half \
				and point.z > box.position.z - _half and point.z < box.end.z + _half:
			reached = true
			break
	if not reached:
		return 0.0
	var deepest: float = 0.0
	var faces: PackedVector3Array = mesh.get_faces()
	for start: int in range(0, faces.size(), 3):
		var a: Vector3 = placement * faces[start]
		var b: Vector3 = placement * faces[start + 1]
		var c: Vector3 = placement * faces[start + 2]
		var longest: float = maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
		var parts: int = clampi(ceili(longest / GRAIN), 1, 30)
		for first: int in parts + 1:
			for second: int in parts + 1 - first:
				deepest = maxf(deepest, _depth(a + (b - a) * first / parts
						+ (c - a) * second / parts))
	return deepest


func _depth(point: Vector3) -> float:
	var depth: float = 0.0
	for index: int in _cells.get(Vector2i(floori(point.x / CELL), floori(point.z / CELL)),
			PackedInt32Array()):
		var away: Vector3 = point - _points[index]
		if away.y < LOW or away.y > HIGH or absf(away.x) > _half or absf(away.z) > _half:
			continue
		var side: Vector3 = _sides[index]
		var across: float = absf(away.x * side.x + away.z * side.z)
		if across < _half and absf(away.x * side.z - away.z * side.x) <= STEP:
			depth = maxf(depth, _half - across)
	return depth
