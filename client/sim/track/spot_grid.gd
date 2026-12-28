class_name SpotGrid
extends RefCounted
## Lugares fijos de la pista repartidos en celdas: encontrar los cercanos no obliga a
## recorrerlos todos en cada paso.

const CELL: float = 16.0

var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _count: int = 0


static func create(points: PackedVector3Array) -> SpotGrid:
	var grid := SpotGrid.new()
	grid._count = points.size()
	for index: int in points.size():
		var cell := Vector2i(floori(points[index].x / CELL), floori(points[index].z / CELL))
		var members: PackedInt32Array = grid._cells.get(cell, PackedInt32Array())
		members.append(index)
		grid._cells[cell] = members
	return grid


func count() -> int:
	return _count


## Agrega a found los índices de las celdas a menos de reach en planta: están todos los
## que cumplen y algunos más.
func collect(center: Vector3, reach: float, found: PackedInt32Array) -> PackedInt32Array:
	for x: int in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for z: int in range(floori((center.z - reach) / CELL),
				floori((center.z + reach) / CELL) + 1):
			var cell := Vector2i(x, z)
			if _cells.has(cell):
				found.append_array(_cells[cell])
	return found
