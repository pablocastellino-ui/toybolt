extends "res://presentation/aircraft_model.gd"
## Avión "fighter": caza de hélice sin armas, con cola en V. Se genera con art/vehicles/build_fighter.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "fighter")
	turbo_mount = Vector3(0.0, 0.55, 1.55)
	hubs = [Vector3(0.0, -0.02, -1.34)]
	wing_tip = Vector3(2.24, 0.38, 0.1)
	socket = Vector3(0.0, -0.44, 0.0)
	engine = Vector3(0.0, 0.2, -1.05)
	soot = Vector4(0.2, 0.05, -0.9, 0.8)
	rear_dents = [
		[Vector3(1.05, 0.36, 0.27), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(-1.05, 0.36, 0.27), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(0.4, 0.42, 1.5), Vector3(0.0, -0.8, -0.6), 0.45],
	]
	dents = [
		[Vector3(1.4, 0.34, -0.48), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(-1.4, 0.34, -0.48), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(2.08, 0.38, -0.08), Vector3(-0.2, -1.0, 0.0), 0.5],
		[Vector3(-2.08, 0.38, -0.08), Vector3(0.2, -1.0, 0.0), 0.5],
		[Vector3(0.42, -0.05, -0.3), Vector3(-1.0, 0.0, 0.0), 0.42],
		[Vector3(-0.22, -0.02, 0.85), Vector3(1.0, 0.0, 0.0), 0.42],
		[Vector3(0.08, 0.36, -0.9), Vector3(0.0, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.08, 0.68, 0.35), Vector3(0.0, -1.0, 0.0), 0.28],
		[Vector3(0.24, 0.5, 0.48), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.24, 0.5, 0.3), Vector3(1.0, 0.0, 0.0), 0.28],
	]
