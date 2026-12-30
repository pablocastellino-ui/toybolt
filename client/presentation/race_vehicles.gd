extends Node3D
## Vehículos en pantalla, interpolados entre pasos, con su número, burbuja, turbo, imán, resorte,
## reloj y tamaño de gigante.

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
const Props: GDScript = preload("res://presentation/prop_models.gd")

## Lo que tarda en duplicarse o volver a su tamaño.
const GROW_SECONDS: float = 0.25
## El centro de un auto va a esta altura sobre el suelo: crece desde ahí, sin hundir las ruedas.
const GROUND_PIVOT: float = 1.15
const SPRING_SECONDS: float = 0.5
## Alto del resorte: aplastado, estirado del todo y al recogerse.
const SPRING_STRETCH: Vector3 = Vector3(0.3, 2.5, 0.2)
## Parte de su vida en la que se estira.
const SPRING_RISE: float = 0.35
const SPRING_WIDTH: float = 1.5
## Bajo el fuselaje de un avión.
const SPRING_UNDER_PLANE: float = 0.5
## Hasta dónde se busca el piso para la sombra de una nave.
const SHADOW_REACH: float = 14.0
const TIMER_HEIGHT: float = 2.7
## El del jugador va chico y a un costado: centrado taparía la pista (RF-81).
const OWN_TIMER_SCALE: float = 0.55
const OWN_TIMER_OFFSET: Vector2 = Vector2(3.2, 2.0)
## Letra del número de un rival; fija en pantalla también si es gigante.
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
var _bubbles: Array[MeshInstance3D] = []
var _timers: Array[Node3D] = []
## Tamaño en pantalla, que sigue con suavidad al de la simulación.
var _sizes: PackedFloat32Array = PackedFloat32Array()
## Resortes abiertos, por participante: nodo, edad y altura del suelo.
var _springs: Dictionary[int, Node3D] = {}
var _spring_ages: Dictionary[int, float] = {}
var _spring_floors: Dictionary[int, float] = {}
var _models: Props = Props.new()
var _time: float = 0.0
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
		number.pixel_size = NUMBER_PIXEL_SIZE
		number.font_size = 48
		number.outline_size = 16
		number.modulate = ToyPalette.CREAM
		number.outline_modulate = ToyPalette.INK
		number.position = Vector3(0, 1.7, 0)
		number.visible = vehicle.id != _source.player_id
		view.add_child(number)
		_numbers.append(number)
		var timer: Node3D = _models.kitchen_timer()
		timer.visible = false
		add_child(timer)
		_timers.append(timer)
		_sizes.append(vehicle.size())


func player_transform() -> Transform3D:
	return _player_transform


## Los números se ven igual de grandes con cualquier lente. Con una más cerrada hay
## desenfoque: escriben profundidad para enfocarse con su auto y no con el fondo.
func scale_numbers(fov: float) -> void:
	var factor: float = tan(deg_to_rad(fov * 0.5)) / tan(deg_to_rad(NUMBER_FOV * 0.5))
	for number: Label3D in _numbers:
		number.pixel_size = NUMBER_PIXEL_SIZE * factor
		if factor < 1.0:
			number.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS


## Tamaño con que se dibuja al jugador, para alejar la cámara.
func player_size() -> float:
	return _sizes[_source.player_id]


## Abre el resorte bajo un vehículo que acaba de usarlo.
func spring(id: int) -> void:
	if not _springs.has(id):
		_springs[id] = _models.spring()
		add_child(_springs[id])
	_spring_ages[id] = 0.0
	_spring_floors[id] = _source.state.vehicles[id].position.y - GROUND_PIVOT * _sizes[id]
	_springs[id].visible = false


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
		var size: float = current.size() if teleported else move_toward(_sizes[current.id],
				current.size(), (VehicleState.GIANT_SIZE - 1.0) / GROW_SECONDS * delta)
		_sizes[current.id] = size
		if size != 1.0:
			view.global_transform *= _grown(current.category, size)
		# Entre pasos avanza desde el anterior, como la posición.
		if from.tilt_ticks != 0:
			view.global_transform *= view.on_two_wheels(
					Tilt.angle(from.tilt_ticks, weight))
		# Al desarmarse el modelo desaparece: quedan las piezas.
		view.visible = not (current.respawn_ticks > 0 and current.integrity <= 0)
		view.set_integrity(current.integrity, delta, teleported or not view.visible)
		_emit_damage(current, view, delta)
		var basis := Basis(current.rotation)
		view.animate(current.linear_velocity.dot(-basis.z) / size, current.angular_velocity.y,
				current.turbo_ticks > 0, delta)
		view.settle(current.linear_velocity.y, current.grounded, delta)
		if current.category == VehicleState.Category.SPACE:
			_update_ship(current, view, size)
		_bubbles[current.id].visible = current.bubble_ticks > 0
		view.set_magnet(current.magnet_ticks > 0, delta)
		_update_timer(current, view, camera)
		# La escala del vehículo también agrandaría la letra.
		_numbers[current.id].pixel_size = NUMBER_PIXEL_SIZE / size
		if camera != null and current.id != _source.player_id:
			_numbers[current.id].visible = camera.global_position.distance_to(
					view.global_position) < NUMBER_DISTANCE
	_update_springs(delta)


func _update_ship(current: VehicleState, view: VehicleView, size: float) -> void:
	view.set_dash(current.dash_ticks, _source.config.space_tuning.dash_cooldown_ticks)
	var at: Vector3 = view.global_position
	var hit: SimHit = _source.world.raycast(at, at + Vector3.DOWN * SHADOW_REACH * size)
	view.set_floor((at.y - hit.position.y) / size if hit.hit else -1.0)


## El origen de un avión o de una nave es su centro; el de un auto está sobre el suelo y crece desde abajo.
static func _grown(category: VehicleState.Category, size: float) -> Transform3D:
	var lift: float = GROUND_PIVOT * (size - 1.0) \
			if category == VehicleState.Category.GROUND else 0.0
	return Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.UP * lift)


## Temporizador sobre quien va frenado por el reloj: mira a la cámara, se bambolea y repiquetea.
func _update_timer(current: VehicleState, view: VehicleView, camera: Camera3D) -> void:
	var timer: Node3D = _timers[current.id]
	timer.visible = view.visible and camera != null and _source.clock_slowed(current)
	if not timer.visible:
		return
	var own: bool = current.id == _source.player_id
	var offset: Vector3 = camera.global_basis.x * OWN_TIMER_OFFSET.x \
			+ Vector3.UP * OWN_TIMER_OFFSET.y if own else Vector3.UP * TIMER_HEIGHT
	var at: Vector3 = view.global_position + offset * _sizes[current.id]
	var toward: Vector3 = camera.global_position - at
	var phase: float = _time + current.id * 0.37
	var ringing: float = 1.0 if fposmod(phase, 0.8) < 0.3 else 0.2
	var turn := Basis.from_euler(Vector3(0.0,
			atan2(toward.x, toward.z) + sin(phase * 3.0) * 0.35, sin(phase * 38.0) * 0.22 * ringing))
	timer.global_transform = Transform3D(
			turn.scaled_local(Vector3.ONE * (OWN_TIMER_SCALE if own else 1.0)), at)


func _update_springs(delta: float) -> void:
	for id: int in _springs.keys():
		_spring_ages[id] += delta
		var t: float = _spring_ages[id] / SPRING_SECONDS
		var node: Node3D = _springs[id]
		if t >= 1.0:
			node.queue_free()
			_springs.erase(id)
			_spring_ages.erase(id)
			_spring_floors.erase(id)
			continue
		var height: float = lerpf(SPRING_STRETCH.x, SPRING_STRETCH.y,
				ease(t / SPRING_RISE, 0.4)) if t < SPRING_RISE else lerpf(SPRING_STRETCH.y,
				SPRING_STRETCH.z, (t - SPRING_RISE) / (1.0 - SPRING_RISE))
		var size: float = _sizes[id]
		var width: float = SPRING_WIDTH * size * (1.0 - smoothstep(0.75, 1.0, t))
		var at: Vector3 = _views[id].global_position
		if _source.state.vehicles[id].category == VehicleState.Category.GROUND:
			at.y = _spring_floors[id]
		else:
			at.y -= SPRING_UNDER_PLANE * size + height * size
		node.visible = _views[id].visible
		# El modelo mide 1,2 de alto.
		node.transform = Transform3D(Basis.from_scale(Vector3(maxf(width, 0.01),
				height * size / 1.2, maxf(width, 0.01))), at)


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
