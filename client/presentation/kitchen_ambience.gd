extends Node3D
## Vida del escenario, solo en el cliente: luz que respira, saltos y recorrido de cámara.
## No toca la simulación. Los autos no son cuerpos físicos, así que cada uno lleva un sensor.

signal jump_started(vehicle: Node3D, lip: Node3D)
signal jump_finished(vehicle: Node3D, air_time: float, distance: float)

enum Mode { RACE, JUMP, TOUR }

## La vista de carrera encuentra este nodo por su grupo.
const GROUP: StringName = &"track_ambience"
const SENSOR_LAYER: int = 1 << 19
const MIN_AIR_TIME: float = 0.1
const MAX_AIR_TIME: float = 3.0

@export_group("Luz")
@export var sun: DirectionalLight3D
## Fracción de la energía. La luz indirecta está horneada y no la acompaña: dejarla baja.
@export_range(0.0, 0.1) var sun_variation: float = 0.04
@export var sun_period: float = 9.0

@export_group("Saltos")
## Un Marker3D por rampa, en el centro del labio, con -Z hacia el salto.
@export var lips: Array[Node3D] = []
@export var lip_size: Vector3 = Vector3(20.0, 5.0, 4.0)
## Distancia del centro del auto al suelo que cuenta como apoyado.
@export var ground_reach: float = 1.7
@export_flags_3d_physics var ground_mask: int = 1

@export_group("Cámara")
## La vista de carrera usa DieCastMacroCamera (foco sobre el vehículo) en vez de la trasera.
@export var macro_camera: bool = false
## Desactivado en carrera: cortar a un plano lateral quita el control al jugador.
@export var jump_camera: bool = false
@export var jump_offset: Vector3 = Vector3(16.0, 1.5, -14.0)
@export var macro_fov: float = 28.0
@export var tour_path: Path3D
@export var tour_speed: float = 24.0
@export var tour_offset: Vector3 = Vector3(5.0, 3.0, 0.0)

var mode: Mode = Mode.RACE

var _camera: Camera3D
var _attributes: CameraAttributesPractical
var _previous: Camera3D
var _subject: Node3D
var _noise: FastNoiseLite = FastNoiseLite.new()
var _sun_energy: float = 0.0
var _time: float = 0.0
var _tour_offset: float = 0.0
var _tour_paused: bool = false
## Auto -> {"lip": Node3D, "from": Vector3, "time": float}
var _jumps: Dictionary[Node3D, Dictionary] = {}


func _ready() -> void:
	add_to_group(GROUP)
	_noise.frequency = 1.0
	if sun != null:
		_sun_energy = sun.light_energy
	for lip: Node3D in lips:
		_add_lip_area(lip)
	_build_camera()


## Llamar una vez por auto visible. subject: el que sigue la cámara de salto.
func track_vehicle(vehicle: Node3D, subject: bool = false) -> void:
	var sensor: Area3D = _make_area(SphereShape3D.new())
	sensor.collision_layer = SENSOR_LAYER
	sensor.monitoring = false
	vehicle.add_child(sensor)
	if subject:
		_subject = vehicle


func start_tour() -> void:
	if tour_path != null:
		_tour_offset = 0.0
		_tour_paused = false
		_set_mode(Mode.TOUR)


func stop_tour() -> void:
	_set_mode(Mode.RACE)


func _process(delta: float) -> void:
	_time += delta
	if sun != null:
		sun.light_energy = _sun_energy \
				* (1.0 + sun_variation * _noise.get_noise_1d(_time / sun_period))
	match mode:
		Mode.JUMP:
			_aim(_subject.global_position, delta)
		Mode.TOUR:
			_update_tour(delta)


func _physics_process(delta: float) -> void:
	for vehicle: Node3D in _jumps.keys():
		if not is_instance_valid(vehicle):
			_jumps.erase(vehicle)
			continue
		var jump: Dictionary = _jumps[vehicle]
		jump["time"] += delta
		var air_time: float = jump["time"]
		if air_time < MIN_AIR_TIME or (air_time < MAX_AIR_TIME and not _on_ground(vehicle)):
			continue
		_jumps.erase(vehicle)
		if vehicle == _subject and mode == Mode.JUMP:
			_set_mode(Mode.RACE)
		if air_time < MAX_AIR_TIME:
			var from: Vector3 = jump["from"]
			jump_finished.emit(vehicle, air_time, from.distance_to(vehicle.global_position))


func _unhandled_input(event: InputEvent) -> void:
	if mode != Mode.TOUR:
		return
	if event.is_action_pressed("ui_accept"):
		_tour_paused = not _tour_paused
	elif event.is_action_pressed("ui_cancel"):
		stop_tour()


func _add_lip_area(lip: Node3D) -> void:
	var shape := BoxShape3D.new()
	shape.size = lip_size
	var area: Area3D = _make_area(shape)
	area.collision_mask = SENSOR_LAYER
	area.monitorable = false
	area.position.y = lip_size.y * 0.5 - 0.5
	lip.add_child(area)
	area.area_entered.connect(_on_lip_entered.bind(lip))


func _make_area(shape: Shape3D) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	area.add_child(collision)
	return area


func _on_lip_entered(sensor: Area3D, lip: Node3D) -> void:
	var vehicle := sensor.get_parent() as Node3D
	if vehicle == null or _jumps.has(vehicle):
		return
	_jumps[vehicle] = {"lip": lip, "from": vehicle.global_position, "time": 0.0}
	jump_started.emit(vehicle, lip)
	if jump_camera and vehicle == _subject and mode == Mode.RACE:
		_camera.global_position = lip.global_transform * jump_offset
		_set_mode(Mode.JUMP)
		_aim(vehicle.global_position, 1.0)


func _on_ground(vehicle: Node3D) -> bool:
	var from: Vector3 = vehicle.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * ground_reach,
			ground_mask)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _build_camera() -> void:
	_attributes = CameraAttributesPractical.new()
	_attributes.dof_blur_near_enabled = true
	_attributes.dof_blur_far_enabled = true
	_attributes.dof_blur_amount = 0.08
	_camera = Camera3D.new()
	_camera.fov = macro_fov
	_camera.near = 0.1
	_camera.far = 1500.0
	_camera.attributes = _attributes
	add_child(_camera)


func _set_mode(next: Mode) -> void:
	if next == mode:
		return
	if mode == Mode.RACE:
		_previous = get_viewport().get_camera_3d()
		_camera.make_current()
	elif next == Mode.RACE and is_instance_valid(_previous):
		_previous.make_current()
	mode = next


func _update_tour(delta: float) -> void:
	var curve: Curve3D = tour_path.curve
	if not _tour_paused:
		_tour_offset = fposmod(_tour_offset + tour_speed * delta, curve.get_baked_length())
	var frame: Transform3D = tour_path.global_transform \
			* curve.sample_baked_with_rotation(_tour_offset, true)
	var ahead: float = fposmod(_tour_offset + 14.0, curve.get_baked_length())
	_camera.global_position = frame * tour_offset
	_aim(tour_path.global_transform * curve.sample_baked(ahead), delta)


## Apunta con suavidad y mantiene el foco sobre el objetivo.
func _aim(target: Vector3, delta: float) -> void:
	var goal: Basis = _camera.global_transform.looking_at(target, Vector3.UP).basis
	_camera.global_basis = _camera.global_basis.orthonormalized().slerp(goal,
			1.0 - exp(-10.0 * delta))
	var distance: float = _camera.global_position.distance_to(target)
	_attributes.dof_blur_near_distance = maxf(distance - 3.0, 0.5)
	_attributes.dof_blur_near_transition = distance * 0.35
	_attributes.dof_blur_far_distance = distance + 4.0
	_attributes.dof_blur_far_transition = distance * 1.2
