extends Node3D
## Modelo con primitivas. El origen es el centro del vehículo; el frente es -Z.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")

const WHEEL_RADIUS: float = 0.45

var category: VehicleState.Category = VehicleState.Category.GROUND
## Color principal de la carrocería.
var paint: ToyPalette.Paint = ToyPalette.Paint.RED

var _wheels: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _propeller: Node3D
var _flame: MeshInstance3D


func _ready() -> void:
	if category == VehicleState.Category.AIR:
		_build_plane()
	else:
		_build_car()


func animate(forward_speed: float, yaw_rate: float, turbo: bool, delta: float) -> void:
	for wheel: Node3D in _wheels:
		wheel.rotate_x(-forward_speed / WHEEL_RADIUS * delta)
	for pivot: Node3D in _front_pivots:
		var direction: float = -1.0 if forward_speed < 0.0 else 1.0
		pivot.rotation.y = clampf(yaw_rate * 0.2 * direction, -0.45, 0.45)
	if _propeller != null:
		_propeller.rotate_z(30.0 * delta)
	if _flame != null:
		_flame.visible = turbo


func _build_car() -> void:
	var body: StandardMaterial3D = ToyPalette.paint(paint)
	_box(Vector3(1.5, 0.45, 2.8), Vector3(0, -0.45, 0), body)
	_box(Vector3(1.2, 0.5, 1.2), Vector3(0, 0.0, 0.2), ToyPalette.plastic(ToyPalette.INK))
	_box(Vector3(1.25, 0.12, 0.9), Vector3(0, 0.3, 0.3), body)
	_box(Vector3(0.3, 0.02, 2.82), Vector3(0, -0.21, 0), ToyPalette.paint(ToyPalette.Paint.WHITE))
	_box(Vector3(1.8, 0.1, 0.45), Vector3(0, 0.15, 1.3),
			ToyPalette.paint(ToyPalette.Paint.YELLOW))
	for side: float in [-0.6, 0.6]:
		_box(Vector3(0.1, 0.35, 0.2), Vector3(side, -0.08, 1.3), body)
		_box(Vector3(0.3, 0.18, 0.05), Vector3(side * 0.8, -0.42, -1.42),
				ToyPalette.plastic(ToyPalette.CREAM))
	for side: float in [-0.85, 0.85]:
		for end: float in [-0.95, 0.95]:
			var pivot := Node3D.new()
			# Las ruedas apoyan en el suelo, 1,15 por debajo del centro.
			pivot.position = Vector3(side, WHEEL_RADIUS - 1.15, end)
			add_child(pivot)
			var wheel := Node3D.new()
			pivot.add_child(wheel)
			_cylinder(wheel, WHEEL_RADIUS, 0.4, ToyPalette.rubber())
			_cylinder(wheel, 0.2, 0.44, ToyPalette.chrome())
			var spoke := _box(Vector3(0.46, 0.1, 0.6), Vector3.ZERO, ToyPalette.chrome())
			spoke.reparent(wheel, false)
			_wheels.append(wheel)
			if end < 0.0:
				_front_pivots.append(pivot)
	_flame = _box(Vector3(0.5, 0.3, 1.0), Vector3(0, -0.45, 1.9),
			ToyPalette.paint(ToyPalette.Paint.ORANGE))
	_flame.visible = false


func _build_plane() -> void:
	var body: StandardMaterial3D = ToyPalette.paint(paint)
	var wings: StandardMaterial3D = ToyPalette.paint(ToyPalette.Paint.YELLOW)
	_box(Vector3(0.7, 0.7, 2.4), Vector3(0, 0, 0), body)
	_box(Vector3(0.55, 0.55, 0.35), Vector3(0, 0, -1.35),
			ToyPalette.plastic(ToyPalette.GREY_PLASTIC))
	_box(Vector3(0.5, 0.35, 0.7), Vector3(0, 0.5, -0.1),
			ToyPalette.paint(ToyPalette.Paint.TURQUOISE))
	_box(Vector3(3.8, 0.12, 0.8), Vector3(0, 0.0, -0.3), wings)
	# Puntas de ala de distinto color para leer el alabeo.
	_box(Vector3(0.45, 0.14, 0.82), Vector3(-1.95, 0.0, -0.3),
			ToyPalette.paint(ToyPalette.Paint.RED))
	_box(Vector3(0.45, 0.14, 0.82), Vector3(1.95, 0.0, -0.3),
			ToyPalette.paint(ToyPalette.Paint.GREEN))
	_box(Vector3(1.6, 0.1, 0.5), Vector3(0, 0.1, 1.15), wings)
	_box(Vector3(0.1, 0.8, 0.5), Vector3(0, 0.55, 1.15), wings)
	_propeller = Node3D.new()
	_propeller.position = Vector3(0, 0, -1.6)
	add_child(_propeller)
	_box(Vector3(1.6, 0.14, 0.05), Vector3.ZERO,
			ToyPalette.plastic(ToyPalette.INK)).reparent(_propeller, false)


func _box(size: Vector3, offset: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)
	return instance


# Cilindro acostado sobre el eje X.
func _cylinder(parent: Node3D, radius: float, width: float,
		material: StandardMaterial3D) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = width
	mesh.radial_segments = 20
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.rotation.z = PI / 2.0
	parent.add_child(instance)
