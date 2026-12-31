extends Node3D
## Sensación de velocidad de una carrera (RF-84): intensidad de cada vehículo, desenfoque de la
## cámara, polvo de las ruedas, estelas de los aviones, chorro y aire caliente de las naves, motas
## del aire y viento. Solo presentación: lee el estado y no agrega nada a la simulación.
##
## Todo se crea al empezar: después no se agregan nodos. Lejos de la cámara no se emite.

const SpeedFeel: GDScript = preload("res://presentation/speed_feel.gd")
const MotionBlur: GDScript = preload("res://presentation/motion_blur.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const RaceVehicles: GDScript = preload("res://presentation/race_vehicles.gd")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const ChaseCamera: GDScript = preload("res://presentation/chase_camera.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const VaporShader: Shader = preload("res://presentation/vapor.gdshader")
const MotesShader: Shader = preload("res://presentation/motes.gdshader")
const PlumeShader: Shader = preload("res://presentation/plume.gdshader")

## Más lejos de la cámara no se emite nada.
const REACH: float = 75.0
## Fracción de partículas según la calidad.
const AMOUNT: Array[float] = [0.35, 0.7, 1.0]
## Emisiones por segundo de polvo de ruedas a la velocidad máxima, y factor al derrapar.
const DUST_RATE: float = 34.0
const DRIFT_FACTOR: float = 2.0
## Un derrape levanta polvo aunque se vaya despacio.
const DRIFT_STRENGTH: float = 0.5
## Intensidad desde la que el aire arrastra miguitas.
const SLIPSTREAM_FROM: float = 0.85
const SLIPSTREAM_RATE: float = 16.0
## Hasta dónde se busca el piso.
const FLOOR_REACH: float = 2.6
## Vibración en pisos blandos respecto de los duros, y en el aire.
const ROUGH_SHAKE: float = 1.8
const AIRBORNE_SHAKE: float = 0.3

const VAPOR_CAPACITY: int = 1024
const VAPOR_LIFE: float = 0.22
const VAPOR_WIDTH: float = 0.05
const VAPOR_OPACITY: float = 0.4
## Giro (rad/s) y subida (u/s) que marcan del todo la estela.
const VAPOR_TURN: float = 1.4
const VAPOR_CLIMB: float = 12.0
## Segundos mínimos entre tramos.
const VAPOR_STEP: float = 1.0 / 60.0

const PLUME_CAPACITY: int = 96
## Largo del chorro en radios de tobera, apenas y a la velocidad máxima.
const PLUME_LENGTH: Vector2 = Vector2(2.0, 10.0)
const HEAT_CAPACITY: int = 16
## Distancia al piso desde la que una nave rápida lo sacude.
const WASH_HEIGHT: float = 6.0
const WASH_RATE: float = 22.0
const HAZE_RATE: float = 30.0

## Motas y briznas según la calidad.
const MOTES: Array[int] = [20, 44, 72]
const LEAVES: Array[int] = [5, 10, 16]
## Zona nítida alrededor del número de un rival: su altura sobre el centro y su radio.
const NUMBER_HEIGHT: float = 1.7
const NUMBER_RADIUS: float = 0.026

## Ajuste «Efecto de velocidad», de 0 a 1.
var strength: float = 1.0

var _source: RaceSource
var _vehicles: RaceVehicles
var _effects: Effects
var _camera: ChaseCamera
var _audio: AudioDirector
var _intensity: PackedFloat32Array = PackedFloat32Array()
var _dust_wait: PackedFloat32Array = PackedFloat32Array()
var _air_wait: PackedFloat32Array = PackedFloat32Array()
## Punta de cada ala en la emisión anterior; INF si la estela está cortada.
var _tips: PackedVector3Array = PackedVector3Array()
var _tip_times: PackedFloat32Array = PackedFloat32Array()
var _vapor: MultiMesh
var _vapor_next: int = 0
var _vapor_material: ShaderMaterial
var _plumes: MultiMesh
## Aire caliente del fotograma: punto y fuerza. Lo dibuja el desenfoque.
var _heat: PackedVector4Array = PackedVector4Array()
var _motes: MultiMeshInstance3D
var _leaves: MultiMeshInstance3D
var _blur: MotionBlur
var _time: float = 0.0
var _camera_position: Vector3 = Vector3.ZERO
var _camera_velocity: Vector3 = Vector3.ZERO
var _camera_cuts: int = -1
## Azar propio de la presentación: no toca el de la carrera.
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(source: RaceSource, vehicles: RaceVehicles, effects: Effects, camera: ChaseCamera,
		audio: AudioDirector) -> void:
	_source = source
	_vehicles = vehicles
	_effects = effects
	_camera = camera
	_audio = audio
	var count: int = source.state.vehicles.size()
	_intensity.resize(count)
	_dust_wait.resize(count)
	_air_wait.resize(count)
	_tips.resize(count * 2)
	_tips.fill(Vector3.INF)
	_tip_times.resize(count)


func _ready() -> void:
	_random.seed = 77
	var ribbon := QuadMesh.new()
	_vapor_material = _material(VaporShader)
	ribbon.material = _vapor_material
	_vapor = _pool(ribbon, VAPOR_CAPACITY).multimesh
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 10
	cone.rings = 4
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = _material(PlumeShader)
	_plumes = _pool(cone, PLUME_CAPACITY).multimesh
	_motes = _make_motes(MOTES[2], Vector2(0.035, 0.035), Color(0.9, 0.85, 0.74), 0.014)
	_leaves = _make_motes(LEAVES[2], Vector2(0.09, 0.2), Color(0.34, 0.36, 0.1), 0.002)
	# Los tramos sin usar no se ven: el sombreador les da ancho cero.
	_vapor.visible_instance_count = VAPOR_CAPACITY
	for index: int in VAPOR_CAPACITY:
		_vapor.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3.ZERO))
		_vapor.set_instance_custom_data(index, Color(0, 0, 0, 0))
	if RenderingServer.get_rendering_device() != null:
		_blur = MotionBlur.new()
		var compositor := Compositor.new()
		var passes: Array[CompositorEffect] = [_blur]
		compositor.compositor_effects = passes
		_camera.compositor = compositor


## Intensidad mostrada de un vehículo (speed_feel.gd).
func intensity(id: int) -> float:
	return _intensity[id]


## Al pasar a mirar un vehículo, su intensidad vuelve a empezar.
func watch(id: int) -> void:
	_intensity[id] = 0.0


## Vibración de la cámara según el apoyo y el piso del vehículo mirado.
func ground_factor(id: int) -> float:
	var vehicle: VehicleState = _source.state.vehicles[id]
	if vehicle.category != VehicleState.Category.GROUND:
		return 1.0
	if not vehicle.grounded:
		return AIRBORNE_SHAKE
	var from: Vector3 = vehicle.position
	var hit: SimHit = _source.world.raycast(from, from + Vector3.DOWN * FLOOR_REACH)
	return ROUGH_SHAKE if hit.hit and hit.surface != null \
			and hit.surface.type == SurfaceProperties.Type.CARPET else 1.0


## Antes de mover la cámara: actualiza la intensidad de cada vehículo.
func measure(weight: float, delta: float) -> void:
	for vehicle: VehicleState in _source.state.vehicles:
		var from: VehicleState = _source.previous(vehicle.id)
		# Desarmado, reapareciendo o teletransportado: empieza de nuevo.
		if vehicle.respawn_ticks > 0 or vehicle.is_eliminated() \
				or from.position.distance_to(vehicle.position) > RaceVehicles.TELEPORT_DISTANCE:
			_intensity[vehicle.id] = 0.0
			_cut_trail(vehicle.id)
			continue
		var speed: float = from.linear_velocity.lerp(vehicle.linear_velocity, weight).length()
		var tuning: VehicleTuning = _source.config.tuning_for(vehicle.category)
		_intensity[vehicle.id] = SpeedFeel.damp(_intensity[vehicle.id], SpeedFeel.speed_ratio(speed,
				tuning.max_speed_for(_source.config.participants[vehicle.id].stats)), delta)


## Después de mover la cámara: emite y coloca los efectos. `watched` es el vehículo seguido.
func update(watched: int, delta: float) -> void:
	_time += delta
	var quality: GraphicsQuality.Level = GraphicsQuality.current
	var eye: Vector3 = _camera.global_position
	_track_camera(eye, delta)
	var views: Array[Node3D] = _vehicles.views()
	var plumes: int = 0
	_heat.clear()
	for vehicle: VehicleState in _source.state.vehicles:
		var view := views[vehicle.id] as VehicleView
		var power: float = _intensity[vehicle.id]
		view.set_intensity(power)
		if not view.visible or eye.distance_to(view.global_position) > REACH:
			_cut_trail(vehicle.id)
			continue
		match vehicle.category:
			VehicleState.Category.GROUND:
				_car(vehicle, view, power, AMOUNT[quality], delta)
			VehicleState.Category.AIR:
				_aircraft(vehicle, view, power, AMOUNT[quality], delta)
			_:
				plumes = _ship(vehicle, view, power, AMOUNT[quality], delta, plumes)
				if GraphicsQuality.HEAT_HAZE[quality] and power > 0.15 and _heat.size() < HEAT_CAPACITY:
					_heat_haze(view, power)
	_plumes.visible_instance_count = plumes
	_vapor_material.set_shader_parameter(&"now", _time)
	var own: float = _intensity[watched]
	_update_air(own, quality)
	_update_blur(own, watched, quality, delta)
	_update_sound(watched, own)


## Velocidad de la cámara para estirar las motas; un corte no cuenta.
func _track_camera(eye: Vector3, delta: float) -> void:
	if _camera.cuts != _camera_cuts or delta <= 0.0:
		_camera_velocity = Vector3.ZERO
		_camera_cuts = _camera.cuts
	else:
		_camera_velocity = _camera_velocity.lerp((eye - _camera_position) / delta,
				1.0 - exp(-12.0 * delta))
	_camera_position = eye


func _car(vehicle: VehicleState, view: VehicleView, power: float, amount: float,
		delta: float) -> void:
	var drifting: bool = vehicle.drift_ticks > 0
	var force: float = maxf(power, DRIFT_STRENGTH) if drifting else power
	if not vehicle.grounded or force < 0.03:
		return
	var id: int = vehicle.id
	_dust_wait[id] += delta * DUST_RATE * amount * minf(force, 1.5) \
			* (DRIFT_FACTOR if drifting else 1.0)
	_air_wait[id] += delta * SLIPSTREAM_RATE * amount * maxf(power - SLIPSTREAM_FROM, 0.0) * 3.0
	if _dust_wait[id] < 1.0 and _air_wait[id] < 1.0:
		return
	var center: Vector3 = view.global_position
	var hit: SimHit = _source.world.raycast(center, center + Vector3.DOWN * FLOOR_REACH)
	if not hit.hit:
		return
	var surface: StringName = &"hard"
	if hit.surface != null:
		surface = StringName(hit.surface.resource_path.get_file().get_basename())
	while _dust_wait[id] >= 1.0:
		_dust_wait[id] -= 1.0
		var side: float = 1.0 if _random.randf() < 0.5 else -1.0
		var at: Vector3 = view.global_transform * view.rear_contact(side)
		at.y = hit.position.y
		# Repartidas en el recorrido del fotograma: sin separación entre bocanadas.
		at -= vehicle.linear_velocity * _random.randf() * delta
		_effects.wheel_trail(at, vehicle.linear_velocity, surface, force)
	while _air_wait[id] >= 1.0:
		_air_wait[id] -= 1.0
		var behind: Vector3 = view.global_transform * Vector3(0.0, -0.6, 2.4)
		_effects.slipstream(behind, vehicle.linear_velocity, hit.position.y)


func _aircraft(vehicle: VehicleState, view: VehicleView, power: float, amount: float,
		delta: float) -> void:
	var id: int = vehicle.id
	var maneuver: float = clampf(absf(vehicle.angular_velocity.y) / VAPOR_TURN
			+ maxf(vehicle.linear_velocity.y, 0.0) / VAPOR_CLIMB, 0.0, 1.0)
	var opacity: float = VAPOR_OPACITY * clampf((power - 0.3) / 0.7, 0.0, 1.3) \
			* (0.12 + 0.88 * maneuver)
	if opacity <= 0.01:
		_cut_trail(id)
	else:
		var span: float = _time - _tip_times[id]
		if span >= VAPOR_STEP * 0.9:
			var tip: Vector3 = view.wing_tip()
			for index: int in 2:
				var local := Vector3(tip.x if index == 0 else -tip.x, tip.y, tip.z)
				var at: Vector3 = view.global_transform * local
				var from: Vector3 = _tips[id * 2 + index]
				if from != Vector3.INF and from.distance_to(at) < RaceVehicles.TELEPORT_DISTANCE:
					_segment(from, at, opacity, minf(span, 0.1))
				_tips[id * 2 + index] = at
			_tip_times[id] = _time
	if vehicle.turbo_ticks <= 0:
		return
	_air_wait[id] += delta * HAZE_RATE * amount
	while _air_wait[id] >= 1.0:
		_air_wait[id] -= 1.0
		_effects.haze(view.global_transform * Vector3(0.0, 0.1, 2.2), vehicle.linear_velocity * 0.8,
				Color(0.85, 0.87, 0.9, 0.12), 0.7)


## Devuelve cuántos chorros hay colocados.
func _ship(vehicle: VehicleState, view: VehicleView, power: float, amount: float, delta: float,
		used: int) -> int:
	var turbo: bool = vehicle.turbo_ticks > 0
	var force: float = clampf(maxf(power, 1.0 if turbo else 0.0), 0.0, 1.5)
	if force > 0.03:
		var length: float = lerpf(PLUME_LENGTH.x, PLUME_LENGTH.y, force)
		for nozzle: Vector4 in view.nozzles():
			if used >= PLUME_CAPACITY:
				break
			var radius: float = nozzle.w * 0.9
			var long: float = nozzle.w * length
			# El cono apunta hacia atrás, con la base en la boca.
			var local := Transform3D(Basis(Vector3(radius, 0, 0), Vector3(0, 0, long),
					Vector3(0, -radius, 0)), Vector3(nozzle.x, nozzle.y, nozzle.z + long * 0.5))
			_plumes.set_instance_transform(used, view.global_transform * local)
			_plumes.set_instance_color(used, Color(1, 1, 1, clampf(force, 0.0, 1.0) * 0.75))
			used += 1
	if power < 0.4:
		return used
	var at: Vector3 = view.global_position
	_air_wait[vehicle.id] += delta * WASH_RATE * amount * minf(power, 1.5)
	if _air_wait[vehicle.id] < 1.0:
		return used
	var hit: SimHit = _source.world.raycast(at, at + Vector3.DOWN * WASH_HEIGHT)
	while _air_wait[vehicle.id] >= 1.0:
		_air_wait[vehicle.id] -= 1.0
		if hit.hit:
			var near: float = 1.0 - (at.y - hit.position.y) / WASH_HEIGHT
			_effects.haze(hit.position + Vector3.UP * 0.3 + view.global_basis.z * 1.5,
					vehicle.linear_velocity * 0.6, Color(0.72, 0.68, 0.6, 0.3 * near), 1.1)
	return used


func _heat_haze(view: VehicleView, power: float) -> void:
	var nozzles: Array[Vector4] = view.nozzles()
	var back: float = nozzles[0].z + 1.0
	var at: Vector3 = view.global_transform * Vector3(0.0, 0.0, back)
	_heat.append(Vector4(at.x, at.y, at.z, clampf(power, 0.0, 1.0)))


func _segment(from: Vector3, to: Vector3, opacity: float, span: float) -> void:
	var slot: int = _vapor_next
	_vapor_next = (slot + 1) % VAPOR_CAPACITY
	var along: Vector3 = to - from
	if along.length_squared() < 0.0001:
		return
	_vapor.set_instance_transform(slot, Transform3D(Basis(along, Vector3.UP, Vector3.BACK),
			(from + to) * 0.5))
	_vapor.set_instance_color(slot, Color(span, 0, 0))
	_vapor.set_instance_custom_data(slot, Color(_time, VAPOR_LIFE, opacity, VAPOR_WIDTH))


func _cut_trail(id: int) -> void:
	_tips[id * 2] = Vector3.INF
	_tips[id * 2 + 1] = Vector3.INF


func _update_air(power: float, quality: GraphicsQuality.Level) -> void:
	var amount: float = smoothstep(0.35, 1.2, power)
	var environment: Environment = get_world_3d().environment
	# Los exteriores son los escenarios sin niebla volumétrica.
	var outdoor: bool = environment != null \
			and environment.has_meta(GraphicsQuality.NO_FOG_META)
	for node: MultiMeshInstance3D in [_motes, _leaves]:
		var leaf: bool = node == _leaves
		node.visible = amount > 0.01 and (outdoor or not leaf)
		if not node.visible:
			continue
		node.multimesh.visible_instance_count = LEAVES[quality] if leaf else MOTES[quality]
		var material := (node.multimesh.mesh as QuadMesh).material as ShaderMaterial
		material.set_shader_parameter(&"amount", amount * (0.9 if leaf else 0.6))
		material.set_shader_parameter(&"camera_velocity", _camera_velocity)


func _update_blur(power: float, watched: int, quality: GraphicsQuality.Level,
		delta: float) -> void:
	if _blur == null:
		return
	var samples: int = GraphicsQuality.SPEED_BLUR_SAMPLES[quality]
	# El aire caliente es del vehículo: sigue aunque el efecto de velocidad esté en 0.
	_blur.enabled = samples > 0 and (strength > 0.0 or GraphicsQuality.HEAT_HAZE[quality])
	if not _blur.enabled:
		return
	_blur.samples = samples
	_blur.amount = strength * smoothstep(0.0, 0.6, power)
	_blur.frame_delta = delta
	_blur.cuts = _camera.cuts
	var spots := PackedVector4Array()
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var views: Array[Node3D] = _vehicles.views()
	for index: int in views.size():
		var at: Vector3 = views[index].global_position + Vector3.UP * NUMBER_HEIGHT
		if index == _source.player_id or index == watched or not views[index].visible \
				or _camera.is_position_behind(at) \
				or _camera.global_position.distance_to(at) > RaceVehicles.NUMBER_DISTANCE:
			continue
		var uv: Vector2 = _camera.unproject_position(at) / screen
		spots.append(Vector4(uv.x, uv.y, NUMBER_RADIUS, 0.0))
	_blur.spots = spots
	_blur.heat = _heat
	_blur.time = fmod(_time, 100.0)


func _update_sound(watched: int, power: float) -> void:
	if _audio == null:
		return
	var vehicle: VehicleState = _source.state.vehicles[watched]
	var rolling: float = 0.0
	if vehicle.category == VehicleState.Category.GROUND and vehicle.grounded \
			and vehicle.respawn_ticks == 0 and not vehicle.is_eliminated():
		var tuning: VehicleTuning = _source.config.tuning_for(vehicle.category)
		rolling = vehicle.linear_velocity.length() / tuning.max_speed_for(
				_source.config.participants[watched].stats)
	_audio.update_speed(power, rolling)


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## Instancias creadas una vez, sin recorte por caja: andan por toda la pista.
func _pool(mesh: Mesh, capacity: int) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(node)
	return node


func _make_motes(capacity: int, size: Vector2, tint: Color,
		exposure: float) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	var material: ShaderMaterial = _material(MotesShader)
	material.set_shader_parameter(&"size", size)
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"exposure", exposure)
	quad.material = material
	var node: MultiMeshInstance3D = _pool(quad, capacity)
	for index: int in capacity:
		node.multimesh.set_instance_transform(index, Transform3D.IDENTITY)
		node.multimesh.set_instance_custom_data(index,
				Color(_random.randf(), _random.randf(), _random.randf(), _random.randf()))
	node.visible = false
	return node
