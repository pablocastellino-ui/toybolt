extends "res://presentation/car_model.gd"
## Auto "buggy": playero con jaula y motor trasero a la vista. Se genera con art/vehicles/build_buggy.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup_car(paint, "buggy", 3.471273)
	wheel_radius = 0.44
	wheel_offset = Vector2(0.73, 1.0)
	softness = 1.15
	rear_dents = [
		[Vector3(0.72, -0.22, 1.55), Vector3(-0.35, -0.45, -1.0), 0.5],
		[Vector3(-0.72, -0.22, 1.55), Vector3(0.35, -0.45, -1.0), 0.5],
	]
	dents = [
		[Vector3(0.4, -0.72, -1.7), Vector3(-0.6, 0.0, 0.8), 0.45],
		[Vector3(-0.4, -0.72, -1.7), Vector3(0.6, 0.0, 0.8), 0.45],
		[Vector3(0.68, -0.62, 0.05), Vector3(-1.0, 0.0, 0.0), 0.5],
		[Vector3(-0.68, -0.62, -0.15), Vector3(1.0, 0.0, 0.0), 0.5],
		[Vector3(0.3, -0.2, 0.82), Vector3(0.0, -1.0, 0.0), 0.45],
		[Vector3(-0.15, -0.2, -1.0), Vector3(0.25, -1.0, 0.0), 0.45],
		[Vector3(0.45, 0.42, 0.3), Vector3(-0.3, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.28, 0.0, -0.42), Vector3(0.0, -0.5, -1.0), 0.3],
		[Vector3(-0.28, 0.0, -0.42), Vector3(0.0, -0.5, -1.0), 0.3],
		[Vector3(0.12, 0.06, -0.38), Vector3(0.0, -0.5, -1.0), 0.3],
	]
	soot = Vector4(0.15, -0.3, 1.05, 0.8)
	engine = Vector3(0.0, -0.35, 1.2)
	turbo_mount = Vector3(0.0, 0.65, 0.52)
