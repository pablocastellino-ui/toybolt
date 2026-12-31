extends "res://presentation/ship_model.gd"
## Nave "freighter": carguero con contenedores y cuatro toberas. Se genera con
## art/vehicles/build_freighter.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "freighter")
	turbo_mount = Vector3(0.0, 0.88, 0.25)
	nozzles = [Vector4(-0.54, 0.32, 1.88, 0.14), Vector4(-0.54, -0.12, 1.88, 0.14), Vector4(0.54, 0.32, 1.88, 0.14), Vector4(0.54, -0.12, 1.88, 0.14)]
	socket = Vector3(0.0, -0.39, 0.0)
	engine = Vector3(0.0, 0.55, 1.4)
	soot = Vector4(0.2, 0.2, 1.5, 0.9)
	rear_dents = [
		[Vector3(0.22, 0.1, 1.68), Vector3(0.0, 0.0, -1.0), 0.45],
		[Vector3(-0.22, 0.1, 1.68), Vector3(0.0, 0.0, -1.0), 0.45],
		[Vector3(0.45, 0.66, 0.8), Vector3(0.0, -1.0, 0.0), 0.5],
	]
	dents = [
		[Vector3(-0.45, 0.66, 0.8), Vector3(0.0, -1.0, 0.0), 0.5],
		[Vector3(0.45, 0.66, -0.15), Vector3(0.0, -1.0, 0.0), 0.5],
		[Vector3(-0.45, 0.66, -0.15), Vector3(0.0, -1.0, 0.0), 0.5],
		[Vector3(0.78, 0.4, 0.8), Vector3(-1.0, 0.0, 0.0), 0.45],
		[Vector3(-0.78, 0.4, -0.1), Vector3(1.0, 0.0, 0.0), 0.45],
		[Vector3(0.6, 0.0, -0.9), Vector3(-1.0, 0.0, 0.0), 0.4],
		[Vector3(0.0, -0.15, -1.72), Vector3(0.0, 0.0, 1.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.18, 0.4, -1.33), Vector3(0.0, -1.0, 0.5), 0.24],
		[Vector3(-0.18, 0.4, -1.33), Vector3(0.0, -1.0, 0.5), 0.24],
		[Vector3(0.0, 0.3, -1.44), Vector3(0.0, -1.0, 0.6), 0.24],
	]
