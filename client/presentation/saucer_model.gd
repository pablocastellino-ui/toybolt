extends "res://presentation/ship_model.gd"
## Nave "saucer": platillo con cúpula de vidrio. Se genera con art/vehicles/build_saucer.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "saucer")
	turbo_mount = Vector3(0.0, 0.42, 0.88)
	nozzles = [Vector4(-0.55, 0.0, 1.1, 0.09), Vector4(0.0, 0.0, 1.23, 0.09), Vector4(0.55, 0.0, 1.1, 0.09)]
	socket = Vector3(0.0, -0.33, 0.0)
	engine = Vector3(0.0, 0.22, 0.9)
	soot = Vector4(0.2, 0.1, 1.0, 0.8)
	rear_dents = [
		[Vector3(0.4, 0.22, 0.8), Vector3(0.0, -1.0, -0.3), 0.45],
		[Vector3(-0.4, 0.22, 0.8), Vector3(0.0, -1.0, -0.3), 0.45],
		[Vector3(0.0, 0.18, 0.96), Vector3(0.0, -1.0, -0.3), 0.45],
	]
	dents = [
		[Vector3(0.93, 0.17, 0.0), Vector3(-0.3, -1.0, 0.0), 0.45],
		[Vector3(-0.93, 0.17, 0.0), Vector3(0.3, -1.0, 0.0), 0.45],
		[Vector3(0.0, 0.17, -0.93), Vector3(0.0, -1.0, 0.3), 0.45],
		[Vector3(0.6, 0.23, -0.55), Vector3(0.0, -1.0, 0.0), 0.42],
		[Vector3(-0.6, 0.23, -0.55), Vector3(0.0, -1.0, 0.0), 0.42],
		[Vector3(0.7, -0.24, 0.45), Vector3(0.0, 1.0, 0.0), 0.4],
		[Vector3(-0.7, -0.24, -0.45), Vector3(0.0, 1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.15, 0.77, 0.1), Vector3(0.0, -1.0, 0.0), 0.28],
		[Vector3(0.45, 0.52, 0.15), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.2, 0.55, -0.42), Vector3(0.0, 0.0, 1.0), 0.28],
	]
