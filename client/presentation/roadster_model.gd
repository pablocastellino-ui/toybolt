extends "res://presentation/car_model.gd"
## Auto "roadster": deportivo descubierto de dos plazas. Se genera con art/vehicles/build_roadster.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup_car(paint, "roadster", 3.47327)
	wheel_radius = 0.37
	wheel_offset = Vector2(0.70, 1.05)
	softness = 0.75
	rear_dents = [
		[Vector3(0.68, -0.45, 1.66), Vector3(-0.35, 0.0, -1.0), 0.55],
		[Vector3(-0.68, -0.45, 1.66), Vector3(0.35, 0.0, -1.0), 0.55],
	]
	dents = [
		[Vector3(0.55, -0.72, -1.66), Vector3(-0.6, 0.0, 0.8), 0.45],
		[Vector3(-0.55, -0.72, -1.66), Vector3(0.6, 0.0, 0.8), 0.45],
		[Vector3(0.82, -0.55, -0.05), Vector3(-1.0, 0.0, 0.0), 0.52],
		[Vector3(-0.82, -0.55, 0.15), Vector3(1.0, 0.0, 0.0), 0.52],
		[Vector3(0.68, -0.26, 1.05), Vector3(-0.3, -1.0, 0.0), 0.45],
		[Vector3(-0.68, -0.26, -1.05), Vector3(0.3, -1.0, 0.0), 0.45],
		[Vector3(-0.2, -0.38, -0.9), Vector3(0.2, -1.0, 0.0), 0.45],
	]
	glass_hits = [
		[Vector3(0.26, -0.18, -0.34), Vector3(0.0, -0.5, 1.0), 0.3],
		[Vector3(-0.26, -0.18, -0.34), Vector3(0.0, -0.5, 1.0), 0.3],
		[Vector3(0.52, -0.18, -0.2), Vector3(-0.6, -0.3, 0.7), 0.28],
	]
	soot = Vector4(0.2, -0.4, -0.95, 0.75)
	engine = Vector3(0.0, -0.38, -1.05)
	turbo_mount = Vector3(0.0, 0.06, 1.3)
