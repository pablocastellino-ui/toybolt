extends Node3D
## Vehículos en pantalla, interpolados entre pasos, con su número, blindaje, cohete, bengalas,
## propulsor de salto y pulso electromagnético.

const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

## Un salto mayor entre dos pasos es un teletransporte: no se interpola.
const TELEPORT_DISTANCE: float = 8.0
## Más lejos, el número de un rival solo ensucia la vista.
const NUMBER_DISTANCE: float = 80.0
const Effects: GDScript = preload("res://presentation/effects.gd")
const Props: GDScript = preload("res://presentation/prop_models.gd")

## El centro de un auto va a esta altura sobre el suelo.
const GROUND_PIVOT: float = 1.15
## Placas del blindaje: costado y largo al que van, y altura. El propio va más chico para no
## tapar la pista (RF-81).
const PLATE_SIDE: float = 1.35
const PLATE_REACH: float = 2.05
const PLATE_HEIGHT: float = -0.25
const OWN_PLATE_SCALE: float = 0.8
const JET_SECONDS: float = 0.45
const JET_OFFSET: Vector3 = Vector3(0.0, -0.45, 0.0)
## Hasta dónde se busca el piso para la sombra de una nave.
const SHADOW_REACH: float = 14.0
const PULSE_SECONDS: float = 0.6
const PULSE_REACH: float = 24.0
const PULSE_COLOR: Color = Color(0.25, 0.8, 1.0)
const COIL_HEIGHT: float = 2.2
## Segundos entre arcos eléctricos sobre un afectado.
const ARC_SECONDS: float = 0.12
## Letra del número de un rival; fija en pantalla.
const NUMBER_PIXEL_SIZE: float = 0.0006
## Campo de visión para el que está calculado ese tamaño.
const NUMBER_FOV: float = 70.0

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
## A quién sigue la cámara; -1 es el jugador. Su número no se muestra.
var followed_id: int = -1
var _followed_transform: Transform3D
var _armors: Array[Node3D] = []
## Propulsores de salto y bobinas del pulso activos, por participante, con su edad.
var _jets: Dictionary[int, Node3D] = {}
var _jet_ages: Dictionary[int, float] = {}
var _pulses: Dictionary[int, Node3D] = {}
var _pulse_ages: Dictionary[int, float] = {}
var _arc_waits: PackedFloat32Array = PackedFloat32Array()
var _models: Props = Props.new()
var _ring_mesh: TorusMesh
var _dome_mesh: SphereMesh
var _time: float = 0.0
var _spark_waits: PackedFloat32Array = PackedFloat32Array()
var _smoke_waits: PackedFloat32Array = PackedFloat32Array()
## Azar propio de la presentación: no toca el de la carrera.
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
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
		_arc_waits.append(0.0)
		var armor: Node3D = _make_armor(vehicle.id == _source.player_id)
		armor.visible = false
		view.add_child(armor)
		_armors.append(armor)
		var number := Label3D.new()
		number.text = str(_source.paint_of(vehicle.id) + 1) + _source.tag_of(vehicle.id)
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.fixed_size = true
		number.pixel_size = NUMBER_PIXEL_SIZE
		number.font_size = 48
		number.outline_size = 16
		number.modulate = ToyPalette.CREAM
		number.outline_modulate = ToyPalette.INK
		number.position = Vector3(0, 1.7, 0)
		number.visible = vehicle.id != _source.player_id
		view.add_child(number)
		_numbers.append(number)


func _make_armor(own: bool) -> Node3D:
	var root := Node3D.new()
	var scale: float = OWN_PLATE_SCALE if own else 1.0
	# Frente, atrás y costados.
	for spot: Array in [[Vector3(0, 0, -PLATE_REACH), 0.0], [Vector3(0, 0, PLATE_REACH), 0.0],
			[Vector3(-PLATE_SIDE, 0, 0), PI * 0.5], [Vector3(PLATE_SIDE, 0, 0), PI * 0.5]]:
		var plate: MeshInstance3D = _models.armor_plate()
		plate.transform = Transform3D(Basis(Vector3.UP, spot[1]).scaled_local(Vector3.ONE * scale),
				spot[0] + Vector3.UP * PLATE_HEIGHT)
		root.add_child(plate)
	return root


func player_transform() -> Transform3D:
	return _player_transform


func followed_transform() -> Transform3D:
	return _player_transform if followed_id < 0 else _followed_transform


## Los números se ven igual de grandes con cualquier lente. Con una más cerrada hay
## desenfoque: escriben profundidad para enfocarse con su auto y no con el fondo.
func scale_numbers(fov: float) -> void:
	var factor: float = tan(deg_to_rad(fov * 0.5)) / tan(deg_to_rad(NUMBER_FOV * 0.5))
	for number: Label3D in _numbers:
		number.pixel_size = NUMBER_PIXEL_SIZE * factor
		if factor < 1.0:
			number.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS


## Prende el propulsor bajo un vehículo que acaba de saltar.
func jump(id: int) -> void:
	if not _jets.has(id):
		var jet: Node3D = _models.jump_jet()
		var fire: MeshInstance3D = _models.flame(0.45, 1.5)
		fire.rotation.x = PI
		fire.position.y = -0.95
		jet.add_child(fire)
		_jets[id] = jet
		add_child(jet)
	_jet_ages[id] = 0.0
	_jets[id].visible = false


## La bobina sobre quien lanza el pulso, con la onda que se expande.
func pulse(id: int) -> void:
	if not _pulses.has(id):
		_pulses[id] = _make_pulse()
		add_child(_pulses[id])
	_pulse_ages[id] = 0.0
	_pulses[id].visible = false


func _make_pulse() -> Node3D:
	if _ring_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = Color(PULSE_COLOR, 0.7)
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.965
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 6
		_ring_mesh.material = material
		var shell := material.duplicate() as StandardMaterial3D
		shell.albedo_color = Color(PULSE_COLOR, 0.07)
		_dome_mesh = SphereMesh.new()
		_dome_mesh.radius = 1.0
		_dome_mesh.height = 2.0
		_dome_mesh.material = shell
	var root := Node3D.new()
	var coil: Node3D = _models.emp_coil()
	coil.position.y = COIL_HEIGHT
	root.add_child(coil)
	for mesh: Mesh in [_ring_mesh, _dome_mesh]:
		var wave := MeshInstance3D.new()
		wave.mesh = mesh
		wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wave)
	return root


## Los nodos en pantalla, por participante.
func views() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	nodes.assign(_views)
	return nodes


func update(weight: float, delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	_time += delta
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
		if current.id == followed_id:
			_followed_transform = view.global_transform
		# Entre pasos avanza desde el anterior, como la posición.
		if from.tilt_ticks != 0:
			view.global_transform *= view.on_two_wheels(
					Tilt.angle(from.tilt_ticks, weight))
		if teleported or not view.visible:
			view.reset_attitude()
		view.global_transform *= view.attitude(view.global_basis.get_rotation_quaternion(),
				current.linear_velocity, current.angular_velocity.y, current.grounded, delta)
		# Al desarmarse el modelo desaparece: quedan las piezas.
		view.visible = not (current.respawn_ticks > 0 and current.integrity <= 0) \
				and not current.is_eliminated()
		view.set_integrity(current.integrity, delta, teleported or not view.visible)
		_emit_damage(current, view, delta)
		var basis := Basis(current.rotation)
		view.animate(current.linear_velocity.dot(-basis.z), current.angular_velocity.y,
				current.turbo_ticks > 0, delta)
		view.settle(current.linear_velocity.y, current.grounded, delta)
		if current.category == VehicleState.Category.SPACE:
			_update_ship(current, view)
		_armors[current.id].visible = current.armor_ticks > 0
		view.set_flares(current.flare_ticks > 0, delta)
		_emit_arcs(current, view, delta)
		if camera != null and current.id != _source.player_id:
			_numbers[current.id].visible = current.id != followed_id \
					and camera.global_position.distance_to(view.global_position) < NUMBER_DISTANCE
	_update_jets(delta)
	_update_pulses(delta)


func _update_ship(current: VehicleState, view: VehicleView) -> void:
	view.set_dash(current.dash_ticks, _source.config.space_tuning.dash_cooldown_ticks)
	var at: Vector3 = view.global_position
	var hit: SimHit = _source.world.raycast(at, at + Vector3.DOWN * SHADOW_REACH)
	view.set_floor(at.y - hit.position.y if hit.hit else -1.0)


## Arcos eléctricos intermitentes mientras el pulso frena al vehículo.
func _emit_arcs(current: VehicleState, view: VehicleView, delta: float) -> void:
	if effects == null or not view.visible or not _source.emp_slowed(current):
		return
	_arc_waits[current.id] -= delta
	if _arc_waits[current.id] <= 0.0:
		_arc_waits[current.id] = ARC_SECONDS * _random.randf_range(0.6, 1.8)
		effects.arcs(view.global_position, current.linear_velocity)


func _update_jets(delta: float) -> void:
	for id: int in _jets.keys():
		_jet_ages[id] += delta
		var node: Node3D = _jets[id]
		if _jet_ages[id] >= JET_SECONDS:
			node.queue_free()
			_jets.erase(id)
			_jet_ages.erase(id)
			continue
		var view: VehicleView = _views[id]
		node.visible = view.visible
		node.position = view.global_position + view.global_basis * JET_OFFSET
		# La llama titila y se apaga.
		var strength: float = 1.0 - _jet_ages[id] / JET_SECONDS
		(node.get_child(1) as MeshInstance3D).scale = Vector3(0.45,
				1.5 * strength * (1.0 + 0.2 * sin(_time * 60.0)), 0.45)


func _update_pulses(delta: float) -> void:
	for id: int in _pulses.keys():
		_pulse_ages[id] += delta
		var node: Node3D = _pulses[id]
		var t: float = _pulse_ages[id] / PULSE_SECONDS
		if t >= 1.0:
			node.queue_free()
			_pulses.erase(id)
			_pulse_ages.erase(id)
			continue
		node.visible = _views[id].visible
		node.position = _views[id].global_position
		(node.get_child(0) as Node3D).rotation.y = _time * 9.0
		var reach: float = lerpf(1.5, PULSE_REACH, ease(t, 0.5))
		for index: int in [1, 2]:
			var wave := node.get_child(index) as MeshInstance3D
			wave.scale = Vector3.ONE * reach
			wave.transparency = smoothstep(0.2, 1.0, t)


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
