extends "res://presentation/ship_model.gd"
## Nave "interceptor": flecha con dos toberas. Se genera con art/vehicles/build_interceptor.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "interceptor")
	turbo_mount = Vector3(0.0, 0.46, 0.85)
	nozzles = [Vector4(-0.43, -0.02, 1.49, 0.17), Vector4(0.43, -0.02, 1.49, 0.17)]
	socket = Vector3(0.0, -0.3, 0.0)
	engine = Vector3(0.0, 0.25, 0.95)
	soot = Vector4(0.15, 0.2, 1.0, 0.8)
	rear_dents = [
		[Vector3(0.43, 0.24, 1.0), Vector3(0.0, -1.0, -0.4), 0.45],
		[Vector3(-0.43, 0.24, 1.0), Vector3(0.0, -1.0, -0.4), 0.45],
		[Vector3(0.0, 0.3, 0.95), Vector3(0.0, -1.0, -0.4), 0.45],
	]
	dents = [
		[Vector3(0.76, -0.04, 1.0), Vector3(0.0, -1.0, 0.0), 0.45],
		[Vector3(-0.76, -0.04, 1.0), Vector3(0.0, -1.0, 0.0), 0.45],
		[Vector3(1.11, 0.18, 1.25), Vector3(-1.0, 0.0, 0.0), 0.36],
		[Vector3(-1.11, 0.18, 1.25), Vector3(1.0, 0.0, 0.0), 0.36],
		[Vector3(0.34, 0.0, -0.3), Vector3(-1.0, 0.0, 0.0), 0.36],
		[Vector3(-0.34, 0.0, 0.3), Vector3(1.0, 0.0, 0.0), 0.36],
		[Vector3(0.0, 0.1, -1.15), Vector3(0.0, -1.0, 0.0), 0.34],
	]
	glass_hits = [
		[Vector3(0.0, 0.65, -0.15), Vector3(0.0, -1.0, 0.0), 0.26],
		[Vector3(0.21, 0.5, -0.1), Vector3(-1.0, 0.0, 0.0), 0.26],
		[Vector3(-0.21, 0.5, -0.3), Vector3(1.0, 0.0, 0.0), 0.26],
	]
