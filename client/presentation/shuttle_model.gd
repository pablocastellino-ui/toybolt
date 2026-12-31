extends "res://presentation/ship_model.gd"
## Nave "shuttle": transbordador corto con deriva. Se genera con art/vehicles/build_shuttle.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "shuttle")
	# Sobre el bulto izquierdo: en el medio atravesaría la deriva.
	turbo_mount = Vector3(-0.36, 0.6, 0.5)
	nozzles = [Vector4(0.0, 0.0, 1.31, 0.22), Vector4(-0.39, -0.21, 1.18, 0.09), Vector4(0.39, -0.21, 1.18, 0.09)]
	socket = Vector3(0.0, -0.4, 0.0)
	engine = Vector3(0.0, 0.38, 0.9)
	soot = Vector4(0.2, 0.2, 0.95, 0.8)
	rear_dents = [
		[Vector3(0.33, 0.45, 0.8), Vector3(0.0, -1.0, -0.3), 0.45],
		[Vector3(-0.33, 0.45, 0.8), Vector3(0.0, -1.0, -0.3), 0.45],
		[Vector3(0.8, -0.14, 0.85), Vector3(0.0, -1.0, 0.0), 0.4],
	]
	dents = [
		[Vector3(-0.8, -0.14, 0.85), Vector3(0.0, -1.0, 0.0), 0.4],
		[Vector3(0.56, 0.05, -0.2), Vector3(-1.0, 0.0, 0.0), 0.5],
		[Vector3(-0.56, 0.05, 0.3), Vector3(1.0, 0.0, 0.0), 0.5],
		[Vector3(0.06, 0.7, 0.95), Vector3(-1.0, 0.0, 0.0), 0.34],
		[Vector3(-0.06, 0.6, 0.85), Vector3(1.0, 0.0, 0.0), 0.34],
		[Vector3(0.0, 0.2, -1.15), Vector3(0.0, -1.0, 0.3), 0.4],
		[Vector3(0.3, 0.44, 0.2), Vector3(0.0, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.0, 0.69, -0.56), Vector3(0.0, -1.0, 0.0), 0.28],
		[Vector3(0.3, 0.52, -0.6), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.3, 0.52, -0.5), Vector3(1.0, 0.0, 0.0), 0.28],
	]
