extends Node3D
## Vehículos en pantalla, interpolados entre pasos, con su número, burbuja y turbo.

const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")

## Un salto mayor entre dos pasos es un teletransporte: no se interpola.
const TELEPORT_DISTANCE: float = 5.0
## Más lejos, el número de un rival solo ensucia la vista.
const NUMBER_DISTANCE: float = 80.0

var _simulation: RaceSimulation
var _options: RaceOptions
var _views: Array[VehicleView] = []
var _numbers: Array[Label3D] = []
var _bubbles: Array[MeshInstance3D] = []
var _previous: Array[VehicleState] = []


func setup(simulation: RaceSimulation, options: RaceOptions) -> void:
	_simulation = simulation
	_options = options


func _ready() -> void:
	var bubble := SphereMesh.new()
	bubble.radius = 2.1
	bubble.height = 4.2
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.45, 0.75, 1.0, 0.16)
	glass.roughness = 0.05
	glass.rim_enabled = true
	bubble.material = glass
	for vehicle: VehicleState in _simulation.state.vehicles:
		var view: VehicleView = VehicleView.new()
		view.category = vehicle.category
		view.paint = _options.paint_of(vehicle.id) as ToyPalette.Paint
		add_child(view)
		_views.append(view)
		var shield := MeshInstance3D.new()
		shield.mesh = bubble
		shield.visible = false
		view.add_child(shield)
		_bubbles.append(shield)
		var number := Label3D.new()
		number.text = str(_options.paint_of(vehicle.id) + 1)
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.fixed_size = true
		number.pixel_size = 0.0006
		number.font_size = 48
		number.outline_size = 16
		number.modulate = ToyPalette.CREAM
		number.outline_modulate = ToyPalette.INK
		number.position = Vector3(0, 1.7, 0)
		number.visible = vehicle.id != _options.player_id()
		view.add_child(number)
		_numbers.append(number)
		_previous.append(vehicle.duplicate_state())


## Llamar antes de cada paso de la simulación.
func remember() -> void:
	for vehicle: VehicleState in _simulation.state.vehicles:
		_previous[vehicle.id] = vehicle.duplicate_state()


func player_transform() -> Transform3D:
	return _views[_options.player_id()].global_transform


func update(weight: float, delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	for current: VehicleState in _simulation.state.vehicles:
		var from: VehicleState = _previous[current.id]
		if from.position.distance_to(current.position) > TELEPORT_DISTANCE:
			from = current
		var view: VehicleView = _views[current.id]
		view.global_transform = Transform3D(Basis(from.rotation.slerp(current.rotation, weight)),
				from.position.lerp(current.position, weight))
		# Al desarmarse el modelo desaparece: quedan las piezas.
		view.visible = not (current.respawn_ticks > 0
				and current.respawn_cause == VehicleState.RespawnCause.WRECK)
		var basis := Basis(current.rotation)
		view.animate(current.linear_velocity.dot(-basis.z), current.angular_velocity.y,
				current.turbo_ticks > 0, delta)
		_bubbles[current.id].visible = current.bubble_ticks > 0
		if camera != null and current.id != _options.player_id():
			_numbers[current.id].visible = camera.global_position.distance_to(
					view.global_position) < NUMBER_DISTANCE
