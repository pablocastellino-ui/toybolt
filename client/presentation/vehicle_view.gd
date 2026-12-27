extends Node3D
## Auto y avión de metal a escala. El origen es el centro del vehículo; el frente es -Z.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const HatchModel: GDScript = preload("res://presentation/hatch_model.gd")
const PlaneModel: GDScript = preload("res://presentation/plane_model.gd")
const TurboPack: GDScript = preload("res://presentation/turbo_pack.gd")

## Apoyo de la pila turbo: techo del auto y centro del ala del avión.
const CAR_TURBO_MOUNT: Vector3 = Vector3(0.0, 0.5, 0.65)
const PLANE_TURBO_MOUNT: Vector3 = Vector3(0.0, 0.75, 0.05)
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")

## Umbrales de las etapas de daño (dirección visual, sección 9).
const DAMAGED_INTEGRITY: int = 60
const CRITICAL_INTEGRITY: int = 30
## Daño visible por segundo: el cambio no salta.
const DAMAGE_RATE: float = 2.5
## Muelle de la carrocería sobre las ruedas: vuelve con un rebote suave.
const SPRING_STIFFNESS: float = 130.0
const SPRING_DAMPING: float = 9.0
const SPRING_LIMIT: Vector2 = Vector2(-0.24, 0.12)
## Cambio de velocidad vertical que se nota, y cuánto pasa a la carrocería.
const JOLT_MIN: float = 3.0
const JOLT_SHARE: float = 0.16

var category: VehicleState.Category = VehicleState.Category.GROUND
## Color principal de la carrocería.
var paint: ToyPalette.Paint = ToyPalette.Paint.RED
## Fija dónde aparecen los golpes; en carrera es el id del vehículo.
var seed_id: int = 0

var _wheels: Array[Node3D] = []
var _front_pivots: Array[Node3D] = []
var _propeller: Node3D
var _turbo: TurboPack
var _model: ToyModel
var _body: Node3D
var _glass: MeshInstance3D
var _blades: MeshInstance3D
var _damage: float = 0.0
var _integrity: int = 100
var _shake: float = 0.0
var _sprung: Array[Node3D] = []
var _sprung_rest: PackedVector3Array = PackedVector3Array()
var _sink: float = 0.0
var _sink_speed: float = 0.0
var _vertical: float = 0.0
## Rueda torcida de cada vehículo.
var _bent_wheel: int = 0


func _ready() -> void:
	if category == VehicleState.Category.AIR:
		_build_plane()
	else:
		_build_car()
	_bent_wheel = seed_id % 4
	if category == VehicleState.Category.GROUND:
		for part: Node3D in [_body, _turbo]:
			_sprung.append(part)
			_sprung_rest.append(part.position)


## La integridad de la simulación; `snap` evita la transición, como al reaparecer.
func set_integrity(integrity: int, delta: float, snap: bool = false) -> void:
	_integrity = integrity
	var target: float = damage_for(integrity)
	var value: float = target if snap else move_toward(_damage, target, DAMAGE_RATE * delta)
	if value == _damage:
		return
	_damage = value
	_model.set_damage(value)


static func damage_for(integrity: int) -> float:
	if integrity > DAMAGED_INTEGRITY:
		return 0.0
	return lerpf(0.3, 1.0, 1.0 - clampf(integrity / float(DAMAGED_INTEGRITY), 0.0, 1.0))


## Giro sobre las ruedas que siguen en el suelo; angle positivo levanta el lado derecho.
static func on_two_wheels(angle: float) -> Transform3D:
	var pivot := Vector3(-signf(angle) * HatchModel.WHEEL_OFFSET.x, -1.15, 0.0)
	var turn := Basis(Vector3.BACK, angle)
	return Transform3D(turn, pivot - turn * pivot)


## Desde donde sale el humo, respecto del centro.
func engine_point() -> Vector3:
	return PlaneModel.ENGINE if category == VehicleState.Category.AIR else HatchModel.ENGINE


func dent_points() -> PackedVector3Array:
	return _model.dent_points()


func animate(forward_speed: float, yaw_rate: float, turbo: bool, delta: float) -> void:
	for wheel: Node3D in _wheels:
		wheel.rotate_x(-forward_speed / HatchModel.WHEEL_RADIUS * delta)
	for pivot: Node3D in _front_pivots:
		var direction: float = -1.0 if forward_speed < 0.0 else 1.0
		pivot.rotation.y = clampf(yaw_rate * 0.2 * direction, -0.45, 0.45)
	if _propeller != null:
		_propeller.rotate_z(30.0 * delta)
	_turbo.set_active(turbo)
	_rattle(delta)


## La caída comprime la suspensión: las ruedas quedan en el suelo y la carrocería baja.
func settle(vertical_speed: float, grounded: bool, delta: float) -> void:
	var jolt: float = vertical_speed - _vertical
	_vertical = vertical_speed
	if _sprung.is_empty():
		return
	if grounded and jolt > JOLT_MIN:
		_sink_speed -= jolt * JOLT_SHARE
	# Paso acotado: un tirón de fotogramas no hace saltar el muelle.
	var step: float = minf(delta, 1.0 / 30.0)
	_sink_speed -= (_sink * SPRING_STIFFNESS + _sink_speed * SPRING_DAMPING) * step
	_sink = clampf(_sink + _sink_speed * step, SPRING_LIMIT.x, SPRING_LIMIT.y)
	for index: int in _sprung.size():
		_sprung[index].position = _sprung_rest[index] + Vector3.UP * _sink


## Piezas flojas y torcidas según el daño.
func _rattle(delta: float) -> void:
	var loose: float = smoothstep(0.0, 0.35, _damage)
	var bent: float = smoothstep(0.55, 0.9, _damage)
	_shake += delta
	# El vidrio suelto golpetea en su marco.
	_glass.position = Vector3(sin(_shake * 71.0), sin(_shake * 93.0), 0.0) * 0.006 * loose \
			+ Vector3.UP * _sink
	for index: int in _wheels.size():
		var pivot: Node3D = _wheels[index].get_parent_node_3d()
		var side: float = signf(pivot.position.x)
		var camber: float = 0.0
		if index == _bent_wheel:
			# Se abre abajo y bailotea al girar.
			camber = side * (0.2 * bent + sin(_wheels[index].rotation.x) * 0.07 * loose)
		pivot.rotation.z = camber
	if _blades != null:
		_blades.position = Vector3(0.05 * bent + 0.012 * loose, 0.0, 0.0)
		_blades.rotation = Vector3(0.1 * loose + 0.08 * bent, 0.14 * bent, 0.0)


func _build_car() -> void:
	var model: HatchModel = HatchModel.new(paint)
	model.setup_damage(seed_id, HatchModel.REAR_DENTS, HatchModel.DENTS, HatchModel.GLASS_HITS,
			HatchModel.SOOT)
	_model = model
	_body = model.body()
	add_child(_body)
	_glass = model.glass()
	add_child(_glass)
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
	_add_turbo(CAR_TURBO_MOUNT)


func _build_plane() -> void:
	var model: PlaneModel = PlaneModel.new(paint)
	model.setup_damage(seed_id, PlaneModel.REAR_DENTS, PlaneModel.DENTS, PlaneModel.GLASS_HITS,
			PlaneModel.SOOT)
	_model = model
	add_child(model.body())
	_glass = model.glass()
	add_child(_glass)
	_propeller = Node3D.new()
	_propeller.position = PlaneModel.HUB
	add_child(_propeller)
	_blades = model.propeller()
	_propeller.add_child(_blades)
	_add_turbo(PLANE_TURBO_MOUNT)


func _add_turbo(mount: Vector3) -> void:
	_turbo = TurboPack.new()
	_turbo.position = mount
	add_child(_turbo)
