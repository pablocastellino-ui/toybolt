extends "res://presentation/aircraft_model.gd"
## Avión "plane": fuselaje con alas, hélice y vidrio. Se genera con art/vehicles/build_plane.py.


func _init(paint: ToyPalette.Paint) -> void:
	_setup(paint, "plane")
	turbo_mount = Vector3(0.0, 0.75, 0.05)
	hubs = [Vector3(0.0, -0.03, -1.44)]
	wing_tip = Vector3(2.23, 0.72, 0.1)
	socket = Vector3(0.0, -0.36, 0.0)
	engine = Vector3(0.0, 0.12, -1.15)
	soot = Vector4(0.12, 0.05, -1.2, 0.8)
	rear_dents = [
		[Vector3(1.05, 0.56, 0.35), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(-1.05, 0.56, 0.35), Vector3(0.0, -0.6, -1.0), 0.6],
		[Vector3(0.45, 0.83, 1.7), Vector3(0.0, -0.8, -0.6), 0.45],
	]
	dents = [
		[Vector3(1.45, 0.48, -0.25), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(-1.45, 0.48, -0.25), Vector3(0.0, -0.3, 1.0), 0.62],
		[Vector3(1.9, 0.5, 0.15), Vector3(-0.2, -1.0, 0.0), 0.6],
		[Vector3(-1.9, 0.5, 0.15), Vector3(0.2, -1.0, 0.0), 0.6],
		[Vector3(0.3, 0.0, -1.2), Vector3(-1.0, 0.0, 0.0), 0.42],
		[Vector3(-0.1, 0.15, -1.1), Vector3(0.0, -1.0, 0.0), 0.42],
		[Vector3(0.3, -0.05, 0.75), Vector3(-1.0, 0.0, 0.0), 0.4],
	]
	glass_hits = [
		[Vector3(0.1, 0.3, -0.58), Vector3(0.0, -1.0, 0.6), 0.28],
		[Vector3(0.32, 0.2, 0.0), Vector3(-1.0, 0.0, 0.0), 0.28],
		[Vector3(-0.32, 0.2, 0.25), Vector3(1.0, 0.0, 0.0), 0.28],
	]
