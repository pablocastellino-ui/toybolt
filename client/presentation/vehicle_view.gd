extends Node3D
## Auto, avión y nave de metal a escala. El origen es el centro del vehículo; el frente es -Z.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const CarModel: GDScript = preload("res://presentation/car_model.gd")
const AircraftModel: GDScript = preload("res://presentation/aircraft_model.gd")
const BoosterPack: GDScript = preload("res://presentation/booster_pack.gd")
const FlarePack: GDScript = preload("res://presentation/flare_pack.gd")
const ToyModel: GDScript = preload("res://presentation/toy_model.gd")
const ShipModel: GDScript = preload("res://presentation/ship_model.gd")
const DiscShader: Shader = preload("res://presentation/blur_disc.gdshader")

## Tope del giro que se muestra (rad/s): más rápido saltaría entre posiciones y se tapa con un
## disco borroso, que aparece entre estos giros reales.
const SPIN_LIMIT: float = 22.0
const SPIN_BLUR: Vector2 = Vector2(20.0, 90.0)
const WHEEL_DISC_OPACITY: float = 0.8
const PROPELLER_DISC_OPACITY: float = 0.4
## Más lejos, el disco no se distingue y no se dibuja.
const DISC_RANGE: float = 40.0
## Cuánto se desvanecen las palas detrás del disco.
const BLADE_FADE: float = 0.55
## Empuje de las toberas que suma la velocidad.
const SPEED_THRUST: float = 0.6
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
const JOLT_MIN: float = 4.5
const JOLT_SHARE: float = 0.11
## La carrocería se inclina hacia afuera de la curva y cabecea al acelerar o frenar: tope
## (radianes) y aceleración (u/s²) que la acerca a él.
const LEAN_ROLL: float = 0.18
const LEAN_ROLL_ACCELERATION: float = 95.0
const LEAN_PITCH: float = 0.075
const LEAN_PITCH_ACCELERATION: float = 52.0
## Coleo: cuánto se cruza el vehículo hacia adentro de la curva (radianes, por categoría), el
## giro (rad/s) que lo acerca a ese tope y el eje de adelante sobre el que gira.
const SWING: Array[float] = [0.14, 0.3, 0.16]
const SWING_TURN: float = 1.6
const SWING_PIVOT: Vector3 = Vector3(0.0, 0.0, -0.9)
## Muelle blando: al enderezar, la cola pasa de largo y vuelve.
const SWING_STIFFNESS: float = 60.0
const SWING_DAMPING: float = 7.0
## Morro arriba o abajo de aviones y naves: exagera el ángulo de la trayectoria, hasta un tope.
const NOSE_GAIN: float = 1.5
const NOSE_LIMIT: float = 0.7
const NOSE_MIN_SPEED: float = 25.0
const NOSE_RESPONSE: float = 12.0
## Altura sobre la que gira, respecto del centro: la de los ejes.
const LEAN_HEIGHT: float = -0.8
## Rapidez con que se mide la aceleración, sin los saltos entre pasos de la simulación.
const LEAN_RESPONSE: float = 9.0
## Flotación de una nave: vaivén (u y radianes) y su rapidez (rad/s).
const HOVER_BOB: float = 0.05
const HOVER_ROLL: float = 0.025
const HOVER_SPEED: float = 2.2
## Inclinación extra de la esquiva y pasos que dura.
const DASH_ROLL: float = 0.55
const DASH_ROLL_TICKS: int = 24
## Empuje de las toberas en reposo, velocidad (u/s) y aceleración (u/s²) que lo llevan al máximo.
const IDLE_THRUST: float = 0.12
const THRUST_SPEED: float = 240.0
const THRUST_ACCELERATION: float = 90.0
const THRUST_RESPONSE: float = 8.0
const HOVER_LIGHT_COLOR: Color = Color("#9CC9FF")
## Sombra bajo la nave: tamaño en planta y altura del volumen que la proyecta.
const SHADOW_SIZE: Vector2 = Vector2(2.9, 3.9)
const SHADOW_DEPTH: float = 1.6

var category: VehicleState.Category = VehicleState.Category.GROUND
## Índice en RaceSetup.ARCHETYPES: decide el modelo.
var archetype: int = 0
## Color principal de la carrocería.
var paint: ToyPalette.Paint = ToyPalette.Paint.RED
## Fija dónde aparecen los golpes; en carrera es el id del vehículo.
var seed_id: int = 0

var _wheels: Array[Node3D] = []
## Discos borrosos de ruedas o hélices.
var _discs: Array[MeshInstance3D] = []
## Intensidad de la velocidad (speed_feel.gd).
var _intensity: float = 0.0
## Mallas de los discos, compartidas: se crean con el primero.
static var _wheel_disc: QuadMesh
static var _propeller_disc: QuadMesh
var _front_pivots: Array[Node3D] = []
var _propellers: Array[Node3D] = []
var _turbo: BoosterPack
var _flares: FlarePack
var _model: ToyModel
var _wheel_radius: float = 1.0
## Distancia de las ruedas al centro, a lo ancho.
var _wheel_track: float = 0.0
var _body: Node3D
var _glass: MeshInstance3D
var _blades: Array[MeshInstance3D] = []
var _damage: float = 0.0
var _integrity: int = 100
var _shake: float = 0.0
var _sprung: Array[Node3D] = []
var _sprung_rest: PackedVector3Array = PackedVector3Array()
var _sink: float = 0.0
var _sink_speed: float = 0.0
var _vertical: float = 0.0
var _grounded: bool = true
## Inclinación de la carrocería y su rapidez: cabeceo y rolido, en radianes.
var _lean: Vector2 = Vector2.ZERO
var _lean_speed: Vector2 = Vector2.ZERO
var _smooth_speed: float = 0.0
## Coleo y su rapidez, y cabeceo agregado; solo se ven.
var _swing: float = 0.0
var _swing_speed: float = 0.0
var _nose: float = 0.0
## Rueda torcida de cada vehículo.
var _bent_wheel: int = 0
## Lo que se mece al flotar; en autos y aviones es el propio vehículo.
var _hull: Node3D
var _shadow: Decal
var _thrust: float = IDLE_THRUST
var _last_speed: float = 0.0
var _dash_roll: float = 0.0
var _hover_time: float = 0.0


func _ready() -> void:
	_model = VehicleModels.create(category, archetype, paint)
	_model.setup_damage(seed_id)
	_hull = self
	if category == VehicleState.Category.SPACE:
		_hull = Node3D.new()
		add_child(_hull)
		_hover_time = seed_id * 1.7
	_body = _model.body()
	_hull.add_child(_body)
	_glass = _model.glass()
	_hull.add_child(_glass)
	match category:
		VehicleState.Category.AIR:
			_add_propellers(_model as AircraftModel)
		VehicleState.Category.SPACE:
			_add_ship(_model as ShipModel)
		_:
			_add_wheels(_model as CarModel)
	_turbo = BoosterPack.new()
	_turbo.position = _model.turbo_mount
	_hull.add_child(_turbo)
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
func on_two_wheels(angle: float) -> Transform3D:
	var pivot := Vector3(-signf(angle) * _wheel_track, -1.15, 0.0)
	var turn := Basis(Vector3.BACK, angle)
	return Transform3D(turn, pivot - turn * pivot)


## Mallas que se ensucian al pasar por barro: carrocería y ruedas.
func dirtiable() -> Array[GeometryInstance3D]:
	var result: Array[GeometryInstance3D] = []
	var roots: Array[Node3D] = [_body]
	roots.append_array(_wheels)
	for root: Node3D in roots:
		if root is GeometryInstance3D:
			result.append(root)
		# Sin dueño: las mallas se agregan por código.
		for child: Node in root.find_children("*", "MeshInstance3D", true, false):
			if not _discs.has(child):
				result.append(child)
	return result


## Desde donde sale el humo, respecto del centro.
func engine_point() -> Vector3:
	return _model.engine


func dent_points() -> PackedVector3Array:
	return _model.dent_points()


## Coleo y morro que se suman a la orientación simulada, sin cambiar el choque ni la cámara.
func attitude(rotation: Quaternion, velocity: Vector3, yaw_rate: float, on_ground: bool,
		delta: float) -> Transform3D:
	var planar: float = Vector2(velocity.x, velocity.z).length()
	var swing: float = 0.0
	if category != VehicleState.Category.GROUND or on_ground:
		swing = SWING[category] * tanh(yaw_rate / SWING_TURN) * minf(planar / NOSE_MIN_SPEED, 1.0)
	# Paso acotado: un tirón de fotogramas no hace saltar el muelle.
	var step: float = minf(delta, 1.0 / 30.0)
	_swing_speed += ((swing - _swing) * SWING_STIFFNESS - _swing_speed * SWING_DAMPING) * step
	_swing += _swing_speed * step
	var nose: float = 0.0
	if category != VehicleState.Category.GROUND:
		var climb: float = atan2(velocity.y, maxf(planar, NOSE_MIN_SPEED))
		nose = clampf(climb * NOSE_GAIN, -NOSE_LIMIT, NOSE_LIMIT) - Basis(rotation).get_euler().x
	_nose = lerpf(_nose, nose, 1.0 - exp(-NOSE_RESPONSE * delta))
	var turn := Basis.from_euler(Vector3(_nose, _swing, 0.0))
	var pivot: Vector3 = SWING_PIVOT if category == VehicleState.Category.GROUND else Vector3.ZERO
	return Transform3D(turn, pivot - turn * pivot)


## Al reaparecer empieza derecho.
func reset_attitude() -> void:
	_swing = 0.0
	_swing_speed = 0.0
	_nose = 0.0


func animate(forward_speed: float, yaw_rate: float, turbo: bool, delta: float) -> void:
	var spin: float = forward_speed / _wheel_radius
	for wheel: Node3D in _wheels:
		wheel.rotate_x(-clampf(spin, -SPIN_LIMIT, SPIN_LIMIT) * delta)
	if category == VehicleState.Category.GROUND:
		_set_disc_opacity(WHEEL_DISC_OPACITY * smoothstep(SPIN_BLUR.x, SPIN_BLUR.y, absf(spin)))
	for pivot: Node3D in _front_pivots:
		var direction: float = -1.0 if forward_speed < 0.0 else 1.0
		pivot.rotation.y = clampf(yaw_rate * 0.2 * direction, -0.45, 0.45)
	for propeller: Node3D in _propellers:
		propeller.rotate_z(30.0 * delta)
	_turbo.set_active(turbo)
	if category == VehicleState.Category.GROUND:
		_sway(forward_speed, yaw_rate, delta)
	_rattle(delta)
	if category == VehicleState.Category.SPACE:
		_float(forward_speed, turbo, delta)


## La hélice se vuelve un disco y las toberas empujan más a medida que se gana velocidad.
func set_intensity(intensity: float) -> void:
	_intensity = intensity
	if category != VehicleState.Category.AIR:
		return
	var regime: float = clampf(intensity, 0.0, 1.0)
	_set_disc_opacity(PROPELLER_DISC_OPACITY * regime)
	for blades: MeshInstance3D in _blades:
		blades.transparency = BLADE_FADE * regime


func _set_disc_opacity(opacity: float) -> void:
	for disc: MeshInstance3D in _discs:
		disc.visible = opacity > 0.01
		if disc.visible:
			disc.set_instance_shader_parameter(&"opacity", opacity)


func _add_disc(parent: Node3D, mesh: QuadMesh, place: Transform3D) -> void:
	var disc := MeshInstance3D.new()
	disc.mesh = mesh
	disc.transform = place
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visible = false
	disc.visibility_range_end = DISC_RANGE
	parent.add_child(disc)
	_discs.append(disc)


static func _disc_mesh(rings: bool) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = DiscShader
	material.set_shader_parameter(&"rings", rings)
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 2.0
	mesh.material = material
	return mesh


## Solo naves: inclinación breve hacia el lado de la esquiva. `ticks` es VehicleState.dash_ticks.
func set_dash(ticks: int, cooldown: int) -> void:
	var elapsed: int = cooldown - absi(ticks)
	_dash_roll = 0.0
	if ticks != 0 and elapsed >= 0 and elapsed < DASH_ROLL_TICKS:
		# Rueda hacia donde va: a la derecha baja el lado derecho.
		_dash_roll = -signf(ticks) * DASH_ROLL * sin(PI * elapsed / DASH_ROLL_TICKS)


## Solo naves: distancia del centro al piso, sin escala; negativa si no hay piso debajo.
func set_floor(distance: float) -> void:
	if _shadow == null:
		return
	_shadow.visible = distance >= 0.0
	# Siempre en vertical: el morro y el alabeo no la corren de lugar.
	_shadow.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y),
			global_position + Vector3.DOWN * distance)


## Vaivén, toberas y esquiva.
func _float(forward_speed: float, turbo: bool, delta: float) -> void:
	_hover_time += delta
	var acceleration: float = (forward_speed - _last_speed) / delta if delta > 0.0 else 0.0
	_last_speed = forward_speed
	var target: float = 1.0 if turbo else clampf(IDLE_THRUST + absf(forward_speed) / THRUST_SPEED
			+ maxf(acceleration, 0.0) / THRUST_ACCELERATION, 0.0, 0.8)
	if not turbo:
		target = maxf(target, IDLE_THRUST + SPEED_THRUST * minf(_intensity, 1.0))
	_thrust = lerpf(_thrust, target, 1.0 - exp(-THRUST_RESPONSE * delta))
	# Con mucho daño las toberas fallan.
	var failing: float = smoothstep(0.55, 0.9, _damage) * maxf(sin(_hover_time * 37.0), 0.0) * 0.5
	(_model as ShipModel).set_thrust(_thrust * (1.0 - failing))
	_hull.position.y = sin(_hover_time * HOVER_SPEED) * HOVER_BOB
	_hull.rotation.z = sin(_hover_time * HOVER_SPEED * 0.6) * HOVER_ROLL + _dash_roll


func _add_ship(model: ShipModel) -> void:
	_hull.add_child(model.glow())
	model.set_thrust(IDLE_THRUST)
	# Luz suave de la flotación, sin sombras.
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, -0.75, 0.0)
	light.light_color = HOVER_LIGHT_COLOR
	light.light_energy = 0.7
	light.light_specular = 0.0
	light.omni_range = 2.6
	_hull.add_child(light)
	_add_shadow()


## Sombra difusa en el piso: dice dónde está la nave aunque el sol caiga de costado.
func _add_shadow() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.45),
			Color(0, 0, 0, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_shadow = Decal.new()
	_shadow.texture_albedo = texture
	_shadow.size = Vector3(SHADOW_SIZE.x, SHADOW_DEPTH, SHADOW_SIZE.y)
	_shadow.visible = false
	add_child(_shadow)


## Se arma la primera vez que hace falta: casi ningún vehículo lo lleva.
func set_flares(active: bool, delta: float) -> void:
	if _flares == null:
		if not active:
			return
		_flares = FlarePack.new(_model.turbo_mount)
		_hull.add_child(_flares)
		if category == VehicleState.Category.GROUND:
			_sprung.append(_flares)
			_sprung_rest.append(Vector3.ZERO)
	_flares.update(active, _turbo.visible, delta)


## La caída comprime la suspensión: las ruedas quedan en el suelo y la carrocería baja.
func settle(vertical_speed: float, grounded: bool, delta: float) -> void:
	var jolt: float = vertical_speed - _vertical
	_vertical = vertical_speed
	_grounded = grounded
	if _sprung.is_empty():
		return
	if grounded and jolt > JOLT_MIN:
		_sink_speed -= jolt * JOLT_SHARE
	# Paso acotado: un tirón de fotogramas no hace saltar el muelle.
	var step: float = minf(delta, 1.0 / 30.0)
	_sink_speed -= (_sink * SPRING_STIFFNESS + _sink_speed * SPRING_DAMPING) * step
	_sink = clampf(_sink + _sink_speed * step, SPRING_LIMIT.x, SPRING_LIMIT.y)
	_pose_sprung()


## Solo autos: rolido en las curvas y cabeceo, con el mismo muelle que la caída. Las ruedas quedan
## en el suelo. En el aire la carrocería vuelve a su lugar.
func _sway(forward_speed: float, yaw_rate: float, delta: float) -> void:
	_smooth_speed = lerpf(_smooth_speed, forward_speed, 1.0 - exp(-LEAN_RESPONSE * delta))
	var target := Vector2.ZERO
	if _grounded:
		var forward: float = (forward_speed - _smooth_speed) * LEAN_RESPONSE
		var lateral: float = forward_speed * yaw_rate
		target = Vector2(LEAN_PITCH * tanh(forward / LEAN_PITCH_ACCELERATION),
				-LEAN_ROLL * tanh(lateral / LEAN_ROLL_ACCELERATION)) * (_model as CarModel).softness
	var step: float = minf(delta, 1.0 / 30.0)
	_lean_speed += ((target - _lean) * SPRING_STIFFNESS - _lean_speed * SPRING_DAMPING) * step
	_lean += _lean_speed * step
	_pose_sprung()


## Lugar de la carrocería sobre las ruedas.
func _sprung_transform() -> Transform3D:
	var pivot := Vector3(0.0, LEAN_HEIGHT, 0.0)
	var turn := Basis.from_euler(Vector3(_lean.x, 0.0, _lean.y))
	return Transform3D(turn, pivot - turn * pivot + Vector3.UP * _sink)


func _pose_sprung() -> void:
	var place: Transform3D = _sprung_transform()
	for index: int in _sprung.size():
		_sprung[index].transform = place * Transform3D(Basis.IDENTITY, _sprung_rest[index])


## Piezas flojas y torcidas según el daño.
func _rattle(delta: float) -> void:
	var loose: float = smoothstep(0.0, 0.35, _damage)
	var bent: float = smoothstep(0.55, 0.9, _damage)
	_shake += delta
	# El vidrio suelto golpetea en su marco.
	_glass.transform = _sprung_transform() * Transform3D(Basis.IDENTITY,
			Vector3(sin(_shake * 71.0), sin(_shake * 93.0), 0.0) * 0.006 * loose)
	for index: int in _wheels.size():
		var pivot: Node3D = _wheels[index].get_parent_node_3d()
		var side: float = signf(pivot.position.x)
		var camber: float = 0.0
		if index == _bent_wheel:
			# Se abre abajo y bailotea al girar.
			camber = side * (0.2 * bent + sin(_wheels[index].rotation.x) * 0.07 * loose)
		pivot.rotation.z = camber
	for blades: MeshInstance3D in _blades:
		blades.position = Vector3(0.05 * bent + 0.012 * loose, 0.0, 0.0)
		blades.rotation = Vector3(0.1 * loose + 0.08 * bent, 0.14 * bent, 0.0)


func _add_wheels(model: CarModel) -> void:
	_wheel_radius = model.wheel_radius
	_wheel_track = model.wheel_offset.x
	for side: float in [-model.wheel_offset.x, model.wheel_offset.x]:
		for end: float in [-model.wheel_offset.y, model.wheel_offset.y]:
			var pivot := Node3D.new()
			# Las ruedas apoyan en el suelo, 1,15 por debajo del centro.
			pivot.position = Vector3(side, model.wheel_radius - 1.15, end)
			add_child(pivot)
			var wheel := Node3D.new()
			pivot.add_child(wheel)
			wheel.add_child(model.wheel(side < 0.0))
			_wheels.append(wheel)
			if _wheel_disc == null:
				_wheel_disc = _disc_mesh(true)
			var face: float = signf(side) * (model.wheel_face() + 0.012)
			_add_disc(pivot, _wheel_disc, Transform3D(Basis(Vector3.UP, PI * 0.5)
					.scaled_local(Vector3.ONE * model.wheel_radius * 0.97), Vector3(face, 0.0, 0.0)))
			if end < 0.0:
				_front_pivots.append(pivot)


func _add_propellers(model: AircraftModel) -> void:
	for hub: Vector3 in model.hubs:
		var propeller := Node3D.new()
		propeller.position = hub
		add_child(propeller)
		_propellers.append(propeller)
		var blades: MeshInstance3D = model.propeller()
		propeller.add_child(blades)
		_blades.append(blades)
		if _propeller_disc == null:
			_propeller_disc = _disc_mesh(false)
		var box: AABB = blades.mesh.get_aabb()
		var radius: float = maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.y, box.end.y))
		_add_disc(self, _propeller_disc,
				Transform3D(Basis.from_scale(Vector3.ONE * radius), hub))


## Punta del ala derecha, respecto del centro. Solo aviones.
func wing_tip() -> Vector3:
	return (_model as AircraftModel).wing_tip


## Bocas de las toberas (centro y radio). Solo naves.
func nozzles() -> Array[Vector4]:
	return (_model as ShipModel).nozzles


## Contacto de la rueda trasera (`side` -1 izquierda, 1 derecha) con el suelo. Solo autos.
func rear_contact(side: float) -> Vector3:
	var model := _model as CarModel
	return Vector3(side * model.wheel_offset.x, -1.15, model.wheel_offset.y)


## Punta del soporte de exhibición, respecto del centro. Solo en aviones y naves.
func socket() -> Vector3:
	if category == VehicleState.Category.SPACE:
		return (_model as ShipModel).socket
	return (_model as AircraftModel).socket
