extends Node3D
## Vehículos en pantalla, interpolados entre pasos, con su número, burbuja y turbo.

const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

## Un salto mayor entre dos pasos es un teletransporte: no se interpola.
const TELEPORT_DISTANCE: float = 5.0
## Más lejos, el número de un rival solo ensucia la vista.
const NUMBER_DISTANCE: float = 80.0
const SoapBubble: Shader = preload("res://presentation/soap_bubble.gdshader")
const Effects: GDScript = preload("res://presentation/effects.gd")

## Segundos entre chispazos de una pieza floja.
const SPARK_SECONDS: Vector2 = Vector2(1.0, 3.0)
## Bocanadas de humo por segundo al entrar en estado crítico y casi destruido.
const SMOKE_RATE: Vector2 = Vector2(8.0, 12.0)

## Quien dibuja chispas y humo de los vehículos dañados.
var effects: Effects

var _source: RaceSource
var _views: Array[VehicleView] = []
var _numbers: Array[Label3D] = []
## Sin la inclinación en dos ruedas: la cámara no debe tambalear.
var _player_transform: Transform3D
var _bubbles: Array[MeshInstance3D] = []
var _spark_waits: PackedFloat32Array = PackedFloat32Array()
var _smoke_waits: PackedFloat32Array = PackedFloat32Array()
## Azar propio de la presentación: no toca el de la carrera.
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	var bubble := SphereMesh.new()
	bubble.radius = 2.1
	bubble.height = 4.2
	var soap := ShaderMaterial.new()
	soap.shader = SoapBubble
	bubble.material = soap
	for vehicle: VehicleState in _source.state.vehicles:
		var view: VehicleView = VehicleView.new()
		view.category = vehicle.category
		view.archetype = RaceSetup.archetype_index(
				_source.config.participants[vehicle.id].stats)
		view.paint = _source.paint_of(vehicle.id) as ToyPalette.Paint
		view.seed_id = vehicle.id
		add_child(view)
		view.set_integrity(vehicle.integrity, 0.0, true)
		_views.append(view)
		_spark_waits.append(_random.randf_range(SPARK_SECONDS.x, SPARK_SECONDS.y))
		_smoke_waits.append(0.0)
		var shield := MeshInstance3D.new()
		shield.mesh = bubble
		shield.visible = false
		shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.add_child(shield)
		_bubbles.append(shield)
		var number := Label3D.new()
		number.text = str(_source.paint_of(vehicle.id) + 1) + _source.tag_of(vehicle.id)
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.fixed_size = true
		number.pixel_size = 0.0006
		number.font_size = 48
		number.outline_size = 16
		number.modulate = ToyPalette.CREAM
		number.outline_modulate = ToyPalette.INK
		number.position = Vector3(0, 1.7, 0)
		number.visible = vehicle.id != _source.player_id
		view.add_child(number)
		_numbers.append(number)


func player_transform() -> Transform3D:
	return _player_transform


## Los nodos en pantalla, por participante.
func views() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	nodes.assign(_views)
	return nodes


func update(weight: float, delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	for current: VehicleState in _source.state.vehicles:
		var from: VehicleState = _source.previous(current.id)
		var teleported: bool = from.position.distance_to(current.position) > TELEPORT_DISTANCE
		if teleported:
			from = current
		var view: VehicleView = _views[current.id]
		var turn: Quaternion = _source.view_rotation(current.id) \
				* from.rotation.slerp(current.rotation, weight)
		view.global_transform = Transform3D(Basis(turn.normalized()),
				from.position.lerp(current.position, weight) + _source.view_offset(current.id))
		if current.id == _source.player_id:
			_player_transform = view.global_transform
		# Entre pasos avanza desde el anterior, como la posición.
		if from.tilt_ticks != 0:
			view.global_transform *= view.on_two_wheels(
					Tilt.angle(from.tilt_ticks, weight))
		# Al desarmarse el modelo desaparece: quedan las piezas.
		view.visible = not (current.respawn_ticks > 0
				and current.respawn_cause == VehicleState.RespawnCause.WRECK)
		view.set_integrity(current.integrity, delta, teleported or not view.visible)
		_emit_damage(current, view, delta)
		var basis := Basis(current.rotation)
		view.animate(current.linear_velocity.dot(-basis.z), current.angular_velocity.y,
				current.turbo_ticks > 0, delta)
		view.settle(current.linear_velocity.y, current.grounded, delta)
		_bubbles[current.id].visible = current.bubble_ticks > 0
		if camera != null and current.id != _source.player_id:
			_numbers[current.id].visible = camera.global_position.distance_to(
					view.global_position) < NUMBER_DISTANCE


## Chispas sueltas desde el 60 % de integridad y humo continuo desde el 30 %.
func _emit_damage(current: VehicleState, view: VehicleView, delta: float) -> void:
	if effects == null or not view.visible or current.integrity > VehicleView.DAMAGED_INTEGRITY:
		return
	var id: int = current.id
	_spark_waits[id] -= delta
	if _spark_waits[id] <= 0.0:
		_spark_waits[id] = _random.randf_range(SPARK_SECONDS.x, SPARK_SECONDS.y)
		var points: PackedVector3Array = view.dent_points()
		# Los primeros golpes de la lista son los que ya se ven.
		var point: Vector3 = points[_random.randi_range(0, 3)]
		effects.damage_sparks(view.global_transform * point, current.linear_velocity)
	if current.integrity > VehicleView.CRITICAL_INTEGRITY:
		return
	_smoke_waits[id] -= delta
	if _smoke_waits[id] <= 0.0:
		var strength: float = clampf(1.0 - current.integrity
				/ float(VehicleView.CRITICAL_INTEGRITY), 0.0, 1.0)
		_smoke_waits[id] = maxf(_smoke_waits[id]
				+ 1.0 / lerpf(SMOKE_RATE.x, SMOKE_RATE.y, strength), 0.0)
		effects.damage_smoke(view.global_transform * view.engine_point(),
				current.linear_velocity, maxf(strength, 0.1))
