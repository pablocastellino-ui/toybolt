extends "res://presentation/car_model.gd"
## Auto "pickup": camioneta de cabina simple con caja. Se genera con art/vehicles/build_pickup.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup_car(paint, "pickup", 3.563173)
	wheel_radius = 0.43
	wheel_offset = Vector2(0.72, 1.03)
	softness = 1.2
	rear_dents = [
		[Vector3(0.7, -0.25, 1.66), Vector3(-0.35, 0.0, -1.0), 0.55],
		[Vector3(-0.7, -0.25, 1.66), Vector3(0.35, 0.0, -1.0), 0.55],
	]
	dents = [
		[Vector3(0.72, -0.68, -1.7), Vector3(-0.6, 0.0, 0.8), 0.5],
		[Vector3(-0.72, -0.68, -1.7), Vector3(0.6, 0.0, 0.8), 0.5],
		[Vector3(0.84, -0.35, -0.1), Vector3(-1.0, 0.0, 0.0), 0.52],
		[Vector3(-0.84, -0.35, 0.15), Vector3(1.0, 0.0, 0.0), 0.52],
		[Vector3(0.85, -0.18, 0.65), Vector3(-1.0, -0.2, 0.0), 0.5],
		[Vector3(-0.5, -0.09, -0.95), Vector3(0.25, -1.0, 0.0), 0.45],
		[Vector3(0.35, 0.46, 0.05), Vector3(-0.35, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.28, 0.18, -0.4), Vector3(0.0, -0.6, 1.0), 0.34],
		[Vector3(-0.2, 0.18, 0.35), Vector3(0.0, 0.0, -1.0), 0.3],
		[Vector3(0.8, 0.15, 0.0), Vector3(-1.0, -0.2, 0.0), 0.3],
	]
	soot = Vector4(0.2, -0.12, -0.9, 0.75)
	engine = Vector3(0.0, -0.1, -1.1)
	turbo_mount = Vector3(0.0, 0.69, 0.05)
