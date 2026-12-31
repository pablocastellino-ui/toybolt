extends "res://presentation/aircraft_model.gd"
## Avión "seaplane": hidroavión de casco con dos motores. Se genera con art/vehicles/build_seaplane.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "seaplane")
	turbo_mount = Vector3(0.0, 0.95, -0.05)
	hubs = [Vector3(-0.98, 0.57, -1.02), Vector3(0.98, 0.57, -1.02)]
	wing_tip = Vector3(2.19, 0.68, 0.1)
	socket = Vector3(0.0, -0.61, 0.0)
	engine = Vector3(0.98, 0.6, -0.9)
	soot = Vector4(0.98, 0.55, -0.7, 0.8)
	rear_dents = [
		[Vector3(1.45, 0.68, 0.28), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(-1.45, 0.68, 0.28), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(0.45, 0.44, 1.55), Vector3(0.0, -0.8, -0.6), 0.45],
	]
	dents = [
		[Vector3(1.45, 0.66, -0.45), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(-1.45, 0.66, -0.45), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(2.02, 0.7, -0.1), Vector3(-0.2, -1.0, 0.0), 0.5],
		[Vector3(-2.02, 0.7, -0.1), Vector3(0.2, -1.0, 0.0), 0.5],
		[Vector3(0.98, 0.84, -0.6), Vector3(0.0, -1.0, 0.0), 0.45],
		[Vector3(0.48, -0.12, -1.0), Vector3(-1.0, 0.0, 0.0), 0.42],
		[Vector3(-0.3, -0.1, 0.9), Vector3(1.0, 0.0, 0.0), 0.42],
	]
	glass_hits = [
		[Vector3(0.13, 0.42, -0.88), Vector3(0.0, -0.5, 1.0), 0.28],
		[Vector3(0.34, 0.33, -0.29), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.34, 0.33, -0.04), Vector3(1.0, 0.0, 0.0), 0.28],
	]
