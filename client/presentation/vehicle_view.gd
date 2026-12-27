extends Node3D
## Auto y avión de metal a escala. El origen es el centro del vehículo; el frente es -Z.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const HatchModel: GDScript = preload("res://presentation/hatch_model.gd")
const PlaneModel: GDScript = preload("res://presentation/plane_model.gd")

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
		wheel.rotate_x(-forward_speed / HatchModel.WHEEL_RADIUS * delta)
	for pivot: Node3D in _front_pivots:
		var direction: float = -1.0 if forward_speed < 0.0 else 1.0
		pivot.rotation.y = clampf(yaw_rate * 0.2 * direction, -0.45, 0.45)
	if _propeller != null:
		_propeller.rotate_z(30.0 * delta)
	if _flame != null:
		_flame.visible = turbo


func _build_car() -> void:
	var model: HatchModel = HatchModel.new(paint)
	add_child(model.body())
	add_child(model.glass())
	for side: float in [-HatchModel.WHEEL_OFFSET.x, HatchModel.WHEEL_OFFSET.x]:
		for end: float in [-HatchModel.WHEEL_OFFSET.y, HatchModel.WHEEL_OFFSET.y]:
			var pivot := Node3D.new()
			# Las ruedas apoyan en el suelo, 1,15 por debajo del centro.
			pivot.position = Vector3(side, HatchModel.WHEEL_RADIUS - 1.15, end)
			add_child(pivot)
			var wheel := Node3D.new()
			pivot.add_child(wheel)
			wheel.add_child(model.wheel(side < 0.0))
			_wheels.append(wheel)
			if end < 0.0:
				_front_pivots.append(pivot)
	_flame = _box(Vector3(0.7, 0.16, 0.8), Vector3(0, -0.8, 2.1),
			ToyPalette.paint(ToyPalette.Paint.ORANGE))
	_flame.visible = false


func _build_plane() -> void:
	var model: PlaneModel = PlaneModel.new(paint)
	add_child(model.body())
	add_child(model.glass())
	_propeller = Node3D.new()
	_propeller.position = PlaneModel.HUB
	add_child(_propeller)
	_propeller.add_child(model.propeller())


func _box(size: Vector3, offset: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)
	return instance

