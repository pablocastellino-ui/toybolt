extends "res://presentation/aircraft_model.gd"
## Avión "biplane": biplano de cabina abierta. Se genera con art/vehicles/build_biplane.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "biplane")
	turbo_mount = Vector3(0.0, 0.95, -0.1)
	hubs = [Vector3(0.0, 0.0, -1.43)]
	wing_tip = Vector3(2.21, 0.66, 0.02)
	socket = Vector3(0.0, -0.42, 0.0)
	engine = Vector3(0.0, 0.2, -1.15)
	soot = Vector4(0.25, 0.0, -1.1, 0.8)
	rear_dents = [
		[Vector3(1.05, 0.7, 0.18), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(-1.05, 0.7, 0.18), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(0.45, 0.1, 1.6), Vector3(0.0, -0.8, -0.6), 0.45],
	]
	dents = [
		[Vector3(1.4, 0.66, -0.45), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(-1.4, 0.66, -0.45), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(2.02, 0.7, -0.1), Vector3(-0.2, -1.0, 0.0), 0.5],
		[Vector3(-2.02, 0.7, -0.1), Vector3(0.2, -1.0, 0.0), 0.5],
		[Vector3(0.45, 0.0, -1.05), Vector3(-1.0, 0.0, 0.0), 0.42],
		[Vector3(-0.26, 0.02, 0.85), Vector3(1.0, 0.0, 0.0), 0.42],
		[Vector3(0.1, 0.45, -0.9), Vector3(0.0, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.0, 0.48, 0.27), Vector3(0.0, -0.3, 1.0), 0.28],
		[Vector3(0.22, 0.42, 0.48), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.22, 0.42, 0.48), Vector3(1.0, 0.0, 0.0), 0.28],
	]
