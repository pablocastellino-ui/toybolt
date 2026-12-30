extends "res://presentation/car_model.gd"
## Auto "hatch": carrocería, rueda y vidrio. Se genera con art/vehicles/build_hatch.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup_car(paint, "hatch", 3.514155)
	turbo_mount = Vector3(0.0, 0.5, 0.65)
	engine = Vector3(0.0, -0.15, -1.25)
	soot = Vector4(0.2, -0.18, -0.95, 0.75)
	rear_dents = [
		[Vector3(0.62, -0.42, 1.72), Vector3(-0.35, 0.0, -1.0), 0.55],
		[Vector3(-0.62, -0.42, 1.72), Vector3(0.35, 0.0, -1.0), 0.55],
	]
	dents = [
		[Vector3(0.7, -0.55, -1.62), Vector3(-0.7, 0.0, 0.7), 0.5],
		[Vector3(-0.7, -0.55, -1.62), Vector3(0.7, 0.0, 0.7), 0.5],
		[Vector3(0.82, -0.4, -0.1), Vector3(-1.0, 0.0, 0.0), 0.52],
		[Vector3(-0.82, -0.4, 0.15), Vector3(1.0, 0.0, 0.0), 0.52],
		[Vector3(0.3, -0.2, -1.15), Vector3(0.0, -1.0, 0.15), 0.48],
		[Vector3(-0.42, 0.25, 0.85), Vector3(0.25, -1.0, 0.0), 0.45],
		[Vector3(0.55, 0.2, 0.25), Vector3(-0.45, -1.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.28, 0.02, -0.45), Vector3(0.0, -1.0, 0.7), 0.36],
		[Vector3(-0.22, 0.02, 1.42), Vector3(0.0, -0.6, -1.0), 0.34],
		[Vector3(0.7, 0.05, 0.05), Vector3(-1.0, -0.2, 0.0), 0.3],
	]
