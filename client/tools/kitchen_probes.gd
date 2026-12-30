extends RefCounted
## Zonas de reflejo de la Cocina, para que todo el circuito refleje el ambiente real.

const Probes: GDScript = preload("res://tools/reflection_probes.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")

const FLOOR: float = Probes.FLOOR
const BLEND: float = Probes.BLEND


## Cajas: desde, hasta y punto de captura. Primero las de la salida: se dibujan de a una.
static func boxes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var under: float = Table.TOP - Table.THICKNESS * 0.5
	# Bajo la mesa y sobre ella; las dos llegan a la pared del sur.
	_split(result, Vector3(Table.WEST, FLOOR, Table.NORTH), Vector3(Table.EAST, under, 138.0),
			3, 0.0)
	_split(result, Vector3(Table.WEST, FLOOR, 138.0), Vector3(Table.EAST, under, Room.SOUTH),
			3, 0.0)
	_split(result, Vector3(Table.WEST, under, Table.NORTH),
			Vector3(Table.EAST, Room.HEIGHT, Room.SOUTH), 2, Table.TOP)
	# Piso abierto, de pared a pared.
	_split(result, Vector3(Room.WEST, FLOOR, Counter.FRONT),
			Vector3(Counter.SIDE, Room.HEIGHT, Table.NORTH), 3, 0.0)
	_split(result, Vector3(Room.WEST, FLOOR, Room.NORTH),
			Vector3(Counter.WEST, Room.HEIGHT, Counter.FRONT), 1, 0.0)
	_split(result, Vector3(Room.WEST, FLOOR, Table.NORTH),
			Vector3(Table.WEST, Room.HEIGHT, Room.SOUTH), 1, 0.0)
	_split(result, Vector3(Table.EAST, FLOOR, Table.NORTH),
			Vector3(Counter.SIDE, Room.HEIGHT, Room.SOUTH), 1, 0.0)
	_split(result, Vector3(Counter.SIDE, FLOOR, Counter.SOUTH),
			Vector3(Room.EAST, Room.HEIGHT, Room.SOUTH), 1, 0.0)
	# Mesada: lado norte y lado este.
	_split(result, Vector3(Counter.WEST, Counter.TOP - BLEND, Room.NORTH),
			Vector3(Room.EAST, Room.HEIGHT, Counter.FRONT), 3, Counter.TOP)
	_split(result, Vector3(Counter.SIDE, Counter.TOP - BLEND, Counter.FRONT),
			Vector3(Room.EAST, Room.HEIGHT, Counter.SOUTH), 1, Counter.TOP)
	return result


# Reparte una zona en `parts` cajas a lo largo del eje X.
static func _split(result: Array[Dictionary], from: Vector3, to: Vector3, parts: int,
		surface: float) -> void:
	var width: float = (to.x - from.x) / parts
	for index: int in parts:
		var near := Vector3(from.x + width * index, from.y, from.z)
		var far := Vector3(near.x + width, to.y, to.z)
		var eye: Vector3 = (near + far) * 0.5
		eye.y = surface + Probes.EYE
		result.append({"from": near, "to": far, "eye": eye})
