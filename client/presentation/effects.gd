extends Node3D
## Efectos especiales de estilo realista (RF-84): explosión, fuego, chispas, humo, polvo,
## salpicaduras y restos, a la escala de la miniatura. Duran poco para no tapar la vista de quien
## va detrás (RF-81).
##
## Cada clase de partícula es un `MultiMesh` creado al empezar que funciona como anillo: ningún
## golpe agrega nodos ni materiales. El azar es propio, ajeno a la simulación.

const EffectMeshes: GDScript = preload("res://presentation/effect_meshes.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const Props: GDScript = preload("res://presentation/prop_models.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")

## TUMBLE: sólidos que giran. SPRITE: nubes animadas. STREAK: chispas. STRETCH: gotas e hilos.
enum Facing { TUMBLE, SPRITE, STREAK, STRETCH }

## Por debajo del centro de un auto está el suelo.
const GROUND_OFFSET: float = 1.1
## Luces de destello simultáneas según la calidad gráfica.
const FLASHES: Array[int] = [0, 2, 4]
const AMOUNT: Array[float] = [0.5, 0.75, 1.0]
const FLASH_SECONDS: float = 0.15
const FLASH_ENERGY: float = 5.0
## Fotogramas en que se dibuja cada material al empezar, para compilarlo fuera de la carrera.
const WARMUP_FRAMES: int = 3


class Kind:
	var node: MultiMeshInstance3D
	var facing: Facing = Facing.TUMBLE
	var capacity: int = 32
	var gravity: float = 25.0
	var drag: float = 0.3
	## Tamaño al final de la vida respecto del inicial.
	var grow: float = 1.0
	## Fracción de la vida desde la que se achica.
	var shrink: float = 0.85
	## Fracción de la velocidad vertical que conserva al rebotar.
	var bounce: float = 0.35
	## Alto en reposo, como fracción del tamaño.
	var rest: float = 0.1
	## Eje propio que queda vertical al asentarse.
	var flat_axis: Vector3 = Vector3.UP
	var sticks: bool = false
	## En los trazos: se enfrían como una chispa; si no, conservan su color.
	var ember: bool = true
	## Recorrido de la animación: inicio, fin y curva.
	var frames: Vector3 = Vector3(0.0, 1.0, 1.0)
	var shadows: bool = false

	var next: int = 0
	var alive: int = 0
	var position: PackedVector3Array = PackedVector3Array()
	var velocity: PackedVector3Array = PackedVector3Array()
	var age: PackedFloat32Array = PackedFloat32Array()
	var life: PackedFloat32Array = PackedFloat32Array()
	var size: PackedFloat32Array = PackedFloat32Array()
	var spin: PackedFloat32Array = PackedFloat32Array()
	var roll: PackedFloat32Array = PackedFloat32Array()
	var floor_y: PackedFloat32Array = PackedFloat32Array()
	var axis: PackedVector3Array = PackedVector3Array()
	var rotation: Array[Quaternion] = []
	var color: PackedColorArray = PackedColorArray()


## Intensidad del destello de luz, de 0 a 1: queda para el ajuste de destellos (RF-75).
var flash_strength: float = 1.0

var _kinds: Dictionary[StringName, Kind] = {}
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _lights: Array[OmniLight3D] = []
var _light_age: PackedFloat32Array = PackedFloat32Array()
var _next_light: int = 0
var _warmup: int = WARMUP_FRAMES


func _ready() -> void:
	_add(&"spark", EffectMeshes.spark(), {facing = Facing.STREAK, capacity = 192,
			gravity = 30.0, drag = 1.2, bounce = 0.45, rest = 0.0, shrink = 1.0})
	_add(&"zap", EffectMeshes.spark(), {facing = Facing.STREAK, capacity = 96,
			gravity = 6.0, drag = 4.0, rest = 0.0, shrink = 1.0, ember = false})
	_add(&"dust", EffectMeshes.cloud(false, 0), {facing = Facing.SPRITE, capacity = 64,
			gravity = 0.0, drag = 3.5, grow = 2.2, shrink = 1.0})
	_add(&"smoke", EffectMeshes.cloud(false, 1), {facing = Facing.SPRITE, capacity = 64,
			gravity = -3.0, drag = 2.2, grow = 1.9, shrink = 1.0})
	_add(&"exhaust", EffectMeshes.cloud(false, 1), {facing = Facing.SPRITE, capacity = 128,
			gravity = -5.0, drag = 1.0, grow = 2.0, shrink = 1.0, frames = Vector3(0.1, 0.9, 1.0)})
	# El humo del motor casi no se ve pegado a la cámara: no tapa a los rivales (RF-81).
	var engine_smoke := (_kinds[&"exhaust"].node.multimesh.mesh as QuadMesh).material
	(engine_smoke as ShaderMaterial).set_shader_parameter("near_fade", Vector2(2.5, 5.0))
	# La explosión pasa rápido por el fuego (primer tercio) y sigue como humo.
	_add(&"fire", EffectMeshes.cloud(true, 2), {facing = Facing.SPRITE, capacity = 24,
			gravity = -1.5, drag = 3.0, grow = 1.35, shrink = 1.0,
			frames = Vector3(0.0, 1.0, 0.85)})
	for index: int in 3:
		_add(StringName("panel%d" % index), EffectMeshes.panel(31 + index), {capacity = 8,
				gravity = 30.0, rest = 0.03, shadows = true})
	_add(&"glass", EffectMeshes.shard(), {capacity = 32, gravity = 30.0, bounce = 0.25,
			rest = 0.03})
	_add(&"wheel", EffectMeshes.wheel(), {capacity = 12, gravity = 30.0, bounce = 0.55,
			rest = 0.16, shadows = true})
	_add(&"axle", EffectMeshes.axle(), {capacity = 6, gravity = 30.0, rest = 0.09,
			flat_axis = Vector3.RIGHT, shadows = true})
	_add(&"screw", EffectMeshes.screw(), {capacity = 24, gravity = 30.0, rest = 0.36,
			flat_axis = Vector3.RIGHT})
	_add(&"washer", EffectMeshes.washer(), {capacity = 24, gravity = 30.0, rest = 0.1})
	_add(&"paper", EffectMeshes.paper(), {capacity = 48, gravity = 12.0, drag = 3.5,
			bounce = 0.0, rest = 0.02})
	_add(&"cap_clear", EffectMeshes.shell(true), {capacity = 8, gravity = 22.0, shrink = 0.75,
			rest = 0.2})
	_add(&"cap_solid", EffectMeshes.shell(false), {capacity = 8, gravity = 22.0, shrink = 0.75,
			rest = 0.2})
	_add(&"cap_ring", EffectMeshes.ring(), {capacity = 4, gravity = 22.0, shrink = 0.75,
			rest = 0.06})
	_add(&"armor", Props.load_meshes()[&"ArmorPlate"], {capacity = 12, gravity = 30.0,
			bounce = 0.4, rest = 0.1, shadows = true})
	# Lo que levanta la velocidad: tenue y sin pegarse a la cámara (RF-81).
	_add(&"wheel_dust", EffectMeshes.cloud(false, 0), {facing = Facing.SPRITE, capacity = 192,
			gravity = -0.8, drag = 2.8, grow = 2.6, shrink = 1.0, frames = Vector3(0.1, 0.9, 1.0)})
	var trail := (_kinds[&"wheel_dust"].node.multimesh.mesh as QuadMesh).material
	(trail as ShaderMaterial).set_shader_parameter("near_fade", Vector2(3.0, 7.0))
	_add(&"grit", EffectMeshes.paper(), {capacity = 160, gravity = 22.0, drag = 1.2,
			bounce = 0.2, rest = 0.02, shrink = 0.7})
	_add(&"spray", EffectMeshes.droplet(), {facing = Facing.STRETCH, capacity = 128,
			gravity = 34.0, drag = 0.8, bounce = 0.0, rest = 0.0, shrink = 0.6})
	for index: int in FLASHES[GraphicsQuality.Level.HIGH]:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.56, 0.22)
		light.omni_range = 11.0
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_age.append(FLASH_SECONDS)


## Chispas de un golpe; con 12 o menos, el roce corto entre autos.
func sparks(at: Vector3, amount: int = 24, floor_y: float = -INF) -> void:
	var scrape: bool = amount <= 12
	for index: int in _count(amount):
		var direction: Vector3 = _direction(-0.25, 0.9)
		_spark(at + direction * 0.5, direction * _random.randf_range(3.0, 11.0 if scrape else 22.0),
				_random.randf_range(0.1, 0.25) if scrape else _random.randf_range(0.18, 0.7),
				floor_y)


## Una bengala desvía un proyectil: chispazo incandescente.
func zap(at: Vector3) -> void:
	for index: int in _count(36):
		var direction: Vector3 = _direction(-0.8, 1.0)
		_emit(_kinds[&"zap"], at + direction * 0.3, direction * _random.randf_range(9.0, 24.0),
				_random.randf_range(0.07, 0.13), _random.randf_range(0.2, 0.45),
				Color(5.0, 2.6, 0.5))


## Arcos eléctricos sobre un vehículo alcanzado por el pulso.
func arcs(at: Vector3, velocity: Vector3) -> void:
	for index: int in _count(9):
		var direction: Vector3 = _direction(-0.6, 1.0)
		_emit(_kinds[&"zap"], at + direction * 1.3,
				velocity + _direction(-1.0, 1.0) * _random.randf_range(4.0, 12.0),
				_random.randf_range(0.04, 0.09), _random.randf_range(0.07, 0.16),
				Color(0.3, 2.6, 6.0))


## Fogonazo del cañón: destello, humo y chispas.
func muzzle_blast(at: Vector3) -> void:
	_flash(at)
	for index: int in _count(5):
		var direction: Vector3 = _direction(-0.1, 0.7)
		_cloud(&"smoke", at + direction * 0.4, direction * _random.randf_range(2.0, 5.0),
				_random.randf_range(0.9, 1.5), _random.randf_range(0.35, 0.6),
				Color(0.6, 0.58, 0.55, 0.45))
	sparks(at, 10)


## Explosión de un obús, una mina o una bomba. `floor_y` es el suelo, si hay.
func explosion(at: Vector3, floor_y: float = -INF, scale: float = 1.2) -> void:
	_blast(at, scale)
	_dust(at, floor_y, scale)
	sparks(at, 30, floor_y)


## Llamarada corta al pisar el napalm.
func ignite(at: Vector3) -> void:
	for index: int in _count(4):
		var direction: Vector3 = _direction(0.4, 1.2)
		_cloud(&"fire", at + direction * 0.6, direction * _random.randf_range(2.0, 4.0),
				_random.randf_range(1.0, 1.6), _random.randf_range(0.35, 0.55), Color.WHITE,
				index * 0.03)


## Golpe sordo: una nube corta y clara.
func thud(at: Vector3) -> void:
	for index: int in _count(5):
		var direction: Vector3 = _direction(-0.2, 0.8)
		_cloud(&"dust", at + direction * 0.3, direction * _random.randf_range(2.0, 5.0),
				_random.randf_range(0.8, 1.3), _random.randf_range(0.25, 0.45),
				Color(0.8, 0.74, 0.64, 0.45))


## Bocanada de humo de un golpe.
func smoke(at: Vector3, color: Color = Color(0.3, 0.29, 0.28, 0.6)) -> void:
	for index: int in _count(3):
		var direction: Vector3 = _direction(0.3, 1.2)
		_cloud(&"smoke", at + direction * 0.5, direction * _random.randf_range(1.5, 3.5),
				_random.randf_range(1.4, 2.2), _random.randf_range(0.7, 1.1), color,
				index * 0.04)


## Impacto de un misil: destello, bola de fuego chica, humo, polvo del suelo y chispas.
## `floor_y` es el suelo; un avión en el aire no lo tiene.
func missile_blast(at: Vector3, floor_y: float = -INF, scale: float = 1.0) -> void:
	_blast(at, scale)
	_dust(at, floor_y, scale)
	sparks(at, 28, floor_y)


## La cápsula de máquina expendedora se abre: cascos, aro y papelitos.
func capsule(at: Vector3, repair: bool, floor_y: float = -INF) -> void:
	var accent: Color = Color("#3E9C89")
	for index: int in 2:
		var side: Vector3 = _direction(0.5, 1.0)
		_solid(&"cap_clear", at + side * 0.3, side * _random.randf_range(4.0, 6.0),
				_random.randf_range(1.0, 1.1), 0.65,
				Color(accent, 0.45) if repair else Color(0.82, 0.9, 0.96, 0.3), floor_y, 9.0)
		var low: Vector3 = _direction(0.0, 0.6)
		_solid(&"cap_solid", at + low * 0.3, low * _random.randf_range(4.0, 6.5),
				_random.randf_range(1.0, 1.1), 0.65, accent if repair else ToyPalette.INK,
				floor_y, 9.0)
	_solid(&"cap_ring", at, _direction(1.0, 1.6) * 5.0, 1.05, 0.6, ToyPalette.CREAM, floor_y,
			8.0)
	for index: int in _count(14):
		var direction: Vector3 = _direction(0.1, 1.3)
		_solid(&"paper", at + direction * 0.3, direction * _random.randf_range(4.0, 11.0),
				_random.randf_range(0.2, 0.38), _random.randf_range(0.5, 0.8),
				accent.lightened(0.45) if repair and index % 2 == 0 else ToyPalette.CREAM, floor_y,
				18.0)


## El blindaje absorbe un golpe: saltan chispas y las placas.
func shield_pop(at: Vector3) -> void:
	sparks(at, 34)
	for index: int in 4:
		var direction: Vector3 = _direction(0.3, 1.0)
		_solid(&"armor", at + direction * 1.6, direction * _random.randf_range(6.0, 11.0),
				_random.randf_range(0.75, 1.0), _random.randf_range(0.8, 1.2), Color.WHITE,
				at.y - GROUND_OFFSET, 14.0)


## Desarme: explosión breve y restos de chapa (con la pintura del participante), vidrio,
## ruedas, eje y tornillería. `floor_y` es el suelo donde rebotan.
func debris(at: Vector3, color: Color, floor_y: float = -INF, wheels: bool = true) -> void:
	_blast(at, 1.3)
	_dust(at, floor_y, 1.3)
	sparks(at, 36, floor_y)
	for index: int in 6:
		_part(StringName("panel%d" % (index % 3)), at, _random.randf_range(1.0, 1.6), color,
				floor_y, 11.0)
	for index: int in _count(14):
		_part(&"glass", at, _random.randf_range(0.15, 0.4), Color.WHITE, floor_y, 16.0)
	# Los aviones y las naves no llevan ruedas.
	if wheels and floor_y != -INF:
		for index: int in 3:
			_part(&"wheel", at, 0.85, Color.WHITE, floor_y, 9.0)
		_part(&"axle", at, 1.5, Color.WHITE, floor_y, 10.0)
	for index: int in _count(5):
		_part(&"screw", at, _random.randf_range(0.26, 0.36), Color.WHITE, floor_y, 18.0)
		_part(&"washer", at, _random.randf_range(0.22, 0.34), Color.WHITE, floor_y, 18.0)


## Bocanada de humo de un vehículo dañado; quien llama la repite. `strength` va de 0 a 1.
func damage_smoke(at: Vector3, velocity: Vector3, strength: float) -> void:
	var amount: float = clampf(strength, 0.0, 1.0)
	var jitter := Vector3(_random.randf_range(-0.15, 0.15), 0.0, _random.randf_range(-0.15, 0.15))
	# Penacho fino: acompaña casi a la velocidad del motor, sube y se disipa pronto.
	_cloud(&"exhaust", at + jitter * 0.5, velocity * 0.9 + jitter
			+ Vector3.UP * _random.randf_range(1.6, 2.6),
			_random.randf_range(0.55, 0.7) + 0.2 * amount, _random.randf_range(0.45, 0.65),
			Color(0.04, 0.036, 0.034, 0.7 + 0.25 * amount))


## Chispas sueltas de una pieza floja.
func damage_sparks(at: Vector3, velocity: Vector3) -> void:
	for index: int in _random.randi_range(3, 6):
		_spark(at, velocity * 0.7 + _direction(-0.4, 0.8) * _random.randf_range(2.0, 8.0),
				_random.randf_range(0.15, 0.45), -INF)


func _process(delta: float) -> void:
	if _warmup > 0:
		_warm_up()
	for kind: Kind in _kinds.values():
		if kind.alive > 0:
			_step(kind, delta)
	for index: int in _lights.size():
		if not _lights[index].visible:
			continue
		_light_age[index] += delta
		var left: float = 1.0 - _light_age[index] / FLASH_SECONDS
		_lights[index].visible = left > 0.0
		_lights[index].light_energy = FLASH_ENERGY * flash_strength * maxf(left, 0.0) * left


## Lo que levanta una rueda trasera según el piso (nombre de su superficie). `velocity` es la
## del vehículo y `strength` la intensidad de la velocidad.
func wheel_trail(at: Vector3, velocity: Vector3, surface: StringName, strength: float) -> void:
	var power: float = minf(strength, 1.5)
	var side: Vector3 = _direction(-0.2, 0.4)
	var drift: Vector3 = velocity * 0.72 + side * 1.6 + Vector3.UP * _random.randf_range(0.8, 2.2)
	var up: Vector3 = at + Vector3.UP * 0.2
	match surface:
		&"water":
			for index: int in _count(4):
				var out: Vector3 = _direction(0.5, 1.4)
				_drop(&"spray", up + out * 0.2,
						velocity * 0.72 + out * _random.randf_range(3.0, 7.0) * power,
						_random.randf_range(0.05, 0.11), _random.randf_range(0.25, 0.45),
						Color(0.8, 0.88, 0.95, 0.55), at.y)
			_cloud(&"wheel_dust", up, drift, 0.5, 0.35, Color(0.85, 0.9, 0.95, 0.16 * power))
		&"grass":
			_grit(up, velocity, Color(0.24, 0.42, 0.12), power, at.y)
			_cloud(&"wheel_dust", up, drift, 0.45, 0.4, Color(0.45, 0.44, 0.28, 0.16 * power))
		&"sand":
			_grit(up, velocity, Color(0.42, 0.29, 0.17), power, at.y)
			_cloud(&"wheel_dust", up, drift, 0.7, 0.55, Color(0.55, 0.43, 0.28, 0.42 * power))
		_:
			# Madera, azulejo o alfombra: polvo fino, apenas visible.
			_cloud(&"wheel_dust", up, drift, 0.45, 0.45, Color(0.72, 0.68, 0.6, 0.2 * power))


## Salpicadura al pasar por un charco o por barro: gotas a los costados y, en el barro,
## pegotes que vuelven a caer. `clumps` distingue el barro.
func splash(at: Vector3, velocity: Vector3, color: Color, power: float, floor_y: float,
		clumps: bool) -> void:
	for index: int in _count(6 if clumps else 9):
		var out: Vector3 = _direction(0.35, 1.5)
		var motion: Vector3 = velocity * 0.6 + out * _random.randf_range(4.0, 10.0) * power
		if clumps:
			_solid(&"grit", at + out * 0.3, motion, _random.randf_range(0.14, 0.3),
					_random.randf_range(0.35, 0.65), color.darkened(_random.randf() * 0.3), floor_y,
					14.0)
		else:
			_drop(&"spray", at + out * 0.3, motion, _random.randf_range(0.1, 0.22),
					_random.randf_range(0.3, 0.55), color, floor_y)
	_cloud(&"wheel_dust", at + Vector3.UP * 0.2, velocity * 0.6 + Vector3.UP * 1.5, 0.7, 0.35,
			Color(color, 0.22 * power))


## Briznas, terrones o miguitas que saltan.
func _grit(at: Vector3, velocity: Vector3, color: Color, power: float, floor_y: float) -> void:
	for index: int in _count(2):
		var out: Vector3 = _direction(0.5, 1.6)
		_solid(&"grit", at + out * 0.2, velocity * 0.68 + out * _random.randf_range(2.0, 6.0) * power,
				_random.randf_range(0.09, 0.2), _random.randf_range(0.35, 0.6),
				color.darkened(_random.randf() * 0.35), floor_y, 16.0)


## Miguitas que arrastra el aire detrás de quien va a toda velocidad.
func slipstream(at: Vector3, velocity: Vector3, floor_y: float) -> void:
	var out: Vector3 = _direction(0.2, 1.0)
	_solid(&"grit", at + out * 0.5, velocity * 0.82 + out * _random.randf_range(1.0, 4.0),
			_random.randf_range(0.04, 0.09), _random.randf_range(0.3, 0.55),
			Color(0.62, 0.5, 0.34), floor_y, 20.0)


## Bruma corta: el impulsor de un avión o el aire que sacude el piso bajo una nave.
func haze(at: Vector3, velocity: Vector3, color: Color, size: float) -> void:
	var out: Vector3 = _direction(-0.1, 0.3)
	_cloud(&"wheel_dust", at + out * 0.4, velocity + out * 2.0, size,
			_random.randf_range(0.3, 0.5), color)


## Soplido de los propulsores laterales de una nave: sale hacia el lado contrario a `side`.
func dash(at: Vector3, side: Vector3) -> void:
	for index: int in _count(9):
		var drift: Vector3 = -side * _random.randf_range(5.0, 12.0) \
				+ _direction(-0.3, 0.3) * 1.5
		_cloud(&"dust", at - side * (1.1 + index * 0.12) + _direction(-0.3, 0.3) * 0.5, drift,
				_random.randf_range(0.3, 0.6), _random.randf_range(0.18, 0.3),
				Color(0.78, 0.86, 0.95, 0.4))


## Polvo al caer de un salto.
func landing(at: Vector3, floor_y: float) -> void:
	_dust(at, floor_y, 0.5)


## Dibuja una partícula diminuta de cada clase frente a la cámara: así los materiales se
## compilan al empezar la carrera y no con el primer misil.
func _warm_up() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	_warmup -= 1
	var at: Vector3 = camera.global_position - camera.global_basis.z * 4.0
	for id: StringName in _kinds:
		_emit(_kinds[id], at, Vector3.ZERO, 0.002, 0.02, Color(1, 1, 1, 0.01))
	for light: OmniLight3D in _lights:
		light.position = at
		light.light_energy = 0.001
		light.visible = _warmup > 0


func _blast(at: Vector3, scale: float) -> void:
	_flash(at + Vector3.UP * 0.6)
	# Una bola principal y dos lóbulos desfasados: ninguna explosión repite la silueta.
	_cloud(&"fire", at + Vector3.UP * 0.3, Vector3.UP * 2.0, 3.6 * scale, 1.15, Color.WHITE,
			0.0, _random.randf_range(-0.35, 0.35))
	for index: int in 2:
		var direction: Vector3 = _direction(0.0, 0.9)
		_cloud(&"fire", at + direction * 0.6 * scale, direction * 5.0,
				_random.randf_range(2.0, 2.6) * scale, _random.randf_range(0.7, 0.95),
				Color.WHITE, 0.02 + index * 0.03, _random.randf_range(-1.2, 1.2))
	for index: int in _count(4):
		var direction: Vector3 = _direction(0.4, 1.4)
		_cloud(&"smoke", at + direction * 0.7, direction * _random.randf_range(1.5, 4.0),
				_random.randf_range(1.6, 2.4) * scale, _random.randf_range(0.9, 1.25),
				Color(0.12, 0.11, 0.1, 0.55), 0.14 + index * 0.03)


func _dust(at: Vector3, floor_y: float, scale: float) -> void:
	if floor_y == -INF:
		return
	var turn: float = _random.randf() * TAU
	var total: int = _count(10)
	for index: int in total:
		var around: float = turn + TAU * (index + _random.randf_range(-0.3, 0.3)) / total
		var side := Vector3(cos(around), 0.0, sin(around))
		_cloud(&"dust", Vector3(at.x, floor_y + 0.45, at.z) + side * 0.8,
				side * _random.randf_range(7.0, 12.0) * scale + Vector3.UP * 0.8,
				_random.randf_range(1.0, 1.6), _random.randf_range(0.45, 0.8),
				Color(0.5, 0.43, 0.34, 0.42))


func _flash(at: Vector3) -> void:
	var limit: int = FLASHES[GraphicsQuality.current]
	if limit == 0 or flash_strength <= 0.0:
		return
	_next_light = (_next_light + 1) % limit
	var light: OmniLight3D = _lights[_next_light]
	light.position = at
	light.light_energy = FLASH_ENERGY * flash_strength
	light.visible = true
	_light_age[_next_light] = 0.0


func _count(amount: int) -> int:
	return maxi(1, roundi(amount * AMOUNT[GraphicsQuality.current]))


## Dirección al azar alrededor, con la componente vertical entre `low` y `high`.
func _direction(low: float, high: float) -> Vector3:
	var turn: float = _random.randf() * TAU
	return Vector3(cos(turn), _random.randf_range(low, high), sin(turn)).normalized()


func _part(id: StringName, at: Vector3, size: float, color: Color, floor_y: float,
		spin: float) -> void:
	var direction: Vector3 = _direction(0.25, 1.2)
	_solid(id, at + direction * _random.randf_range(0.2, 0.9),
			direction * _random.randf_range(5.0, 13.0), size, _random.randf_range(1.5, 2.2),
			color, floor_y, spin)


func _solid(id: StringName, at: Vector3, velocity: Vector3, size: float, life: float,
		color: Color, floor_y: float, spin: float, delay: float = 0.0) -> void:
	var kind: Kind = _kinds[id]
	var slot: int = _emit(kind, at, velocity, size, life, color, floor_y, delay)
	var axis := Vector3(_random.randf_range(-1, 1), _random.randf_range(-1, 1),
			_random.randf_range(-1, 1)).normalized()
	kind.axis[slot] = axis
	kind.spin[slot] = _random.randf_range(0.4, 1.0) * spin
	# Las manchas nacen apoyadas; el resto, en cualquier posición.
	kind.rotation[slot] = Quaternion(Vector3.UP, _random.randf() * TAU) if spin == 0.0 \
			else Quaternion(axis, _random.randf() * TAU)


func _drop(id: StringName, at: Vector3, velocity: Vector3, size: float, life: float,
		color: Color, floor_y: float) -> void:
	_emit(_kinds[id], at, velocity, size, life, color, floor_y)


func _spark(at: Vector3, velocity: Vector3, life: float, floor_y: float) -> void:
	_emit(_kinds[&"spark"], at, velocity, _random.randf_range(0.025, 0.055), life,
			Color.WHITE, floor_y)


func _cloud(id: StringName, at: Vector3, velocity: Vector3, size: float, life: float,
		color: Color, delay: float = 0.0, roll: float = INF) -> void:
	var kind: Kind = _kinds[id]
	var slot: int = _emit(kind, at, velocity, size, life, color, -INF, delay)
	kind.roll[slot] = _random.randf_range(-0.6, 0.6) if roll == INF else roll
	kind.spin[slot] = _random.randf_range(-0.5, 0.5)


func _emit(kind: Kind, at: Vector3, velocity: Vector3, size: float, life: float, color: Color,
		floor_y: float = -INF, delay: float = 0.0) -> int:
	var slot: int = kind.next
	kind.next = (slot + 1) % kind.capacity
	if kind.age[slot] >= kind.life[slot]:
		kind.alive += 1
	kind.position[slot] = at
	kind.velocity[slot] = velocity
	kind.age[slot] = -delay
	kind.life[slot] = life
	kind.size[slot] = size
	kind.color[slot] = color
	kind.floor_y[slot] = floor_y
	kind.roll[slot] = 0.0
	kind.spin[slot] = 0.0
	return slot


func _add(id: StringName, mesh: Mesh, values: Dictionary) -> void:
	var kind := Kind.new()
	for key: String in values:
		kind.set(key, values[key])
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = kind.capacity
	multimesh.visible_instance_count = 0
	kind.node = MultiMeshInstance3D.new()
	kind.node.multimesh = multimesh
	kind.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind.shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Las partículas andan por toda la pista.
	kind.node.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	kind.node.visible = false
	add_child(kind.node)
	kind.position.resize(kind.capacity)
	kind.velocity.resize(kind.capacity)
	kind.axis.resize(kind.capacity)
	kind.age.resize(kind.capacity)
	kind.life.resize(kind.capacity)
	kind.size.resize(kind.capacity)
	kind.spin.resize(kind.capacity)
	kind.roll.resize(kind.capacity)
	kind.floor_y.resize(kind.capacity)
	kind.color.resize(kind.capacity)
	kind.rotation.resize(kind.capacity)
	kind.rotation.fill(Quaternion.IDENTITY)
	_kinds[id] = kind


## Avanza las partículas vivas de una clase y las escribe seguidas en su `MultiMesh`.
func _step(kind: Kind, delta: float) -> void:
	var multimesh: MultiMesh = kind.node.multimesh
	var slow: float = exp(-kind.drag * delta)
	var fall: Vector3 = Vector3.DOWN * kind.gravity * delta
	var shown: int = 0
	for slot: int in kind.capacity:
		var age: float = kind.age[slot]
		var life: float = kind.life[slot]
		if age >= life:
			continue
		age += delta
		kind.age[slot] = age
		if age >= life:
			kind.alive -= 1
			continue
		if age < 0.0:
			continue
		var t: float = age / life
		var velocity: Vector3 = kind.velocity[slot] * slow + fall
		var point: Vector3 = kind.position[slot] + velocity * delta
		var size: float = kind.size[slot]
		var ground: float = kind.floor_y[slot] + kind.rest * size
		var grounded: bool = point.y <= ground
		if grounded:
			point.y = ground
			if kind.sticks or velocity.y > -2.5:
				velocity = Vector3.ZERO if kind.sticks else Vector3(velocity.x, 0.0, velocity.z) \
						* exp(-7.0 * delta)
			else:
				velocity = Vector3(velocity.x * 0.6, -velocity.y * kind.bounce, velocity.z * 0.6)
				kind.spin[slot] *= 0.6
		kind.position[slot] = point
		kind.velocity[slot] = velocity
		if t > kind.shrink:
			size *= 1.0 - (t - kind.shrink) / (1.0 - kind.shrink)
		var color: Color = kind.color[slot]
		var custom: Color = Color(0, 0, 0, 0)
		var basis: Basis
		match kind.facing:
			Facing.TUMBLE:
				var turn: Quaternion = kind.rotation[slot]
				if grounded and velocity.y <= 0.0:
					# Se acuesta de a poco sobre su cara plana.
					var up: Vector3 = turn * kind.flat_axis
					var flat := Vector3(up.x, 0.0, up.z).normalized() \
							if kind.flat_axis == Vector3.RIGHT else Vector3.UP
					if flat != Vector3.ZERO:
						turn = turn.slerp((Quaternion(up, flat) * turn).normalized(),
								1.0 - exp(-12.0 * delta))
				elif kind.spin[slot] != 0.0:
					turn = (Quaternion(kind.axis[slot], kind.spin[slot] * delta) * turn).normalized()
				kind.rotation[slot] = turn
				basis = Basis(turn).scaled_local(Vector3.ONE * size)
			Facing.SPRITE:
				size = kind.size[slot] * lerpf(1.0, kind.grow, 1.0 - (1.0 - t) * (1.0 - t))
				basis = Basis.from_scale(Vector3.ONE * size)
				kind.roll[slot] += kind.spin[slot] * delta
				custom = Color(lerpf(kind.frames.x, kind.frames.y, pow(t, kind.frames.z)),
						kind.roll[slot], size * 0.22, 0.0)
				# Aparece de golpe y se disipa al final.
				color.a *= minf(t * 12.0, 1.0) * (1.0 - smoothstep(0.55, 1.0, t))
				if kind == _kinds[&"fire"]:
					color.r = 1.0 - smoothstep(0.15, 0.42, t)
			Facing.STREAK:
				var speed: float = velocity.length()
				var direction: Vector3 = velocity / maxf(speed, 0.001)
				var length: float = clampf(speed * 0.032, size * 2.0, 0.8)
				var side: Vector3 = direction.cross(Vector3.UP if absf(direction.y) < 0.95
						else Vector3.RIGHT).normalized()
				basis = Basis(side * size, direction * length, side.cross(direction) * size)
				if kind.ember:
					color = _ember(t)
				else:
					color.a = 1.0 - t * t
			Facing.STRETCH:
				if kind.sticks and grounded:
					basis = Basis.from_scale(Vector3(2.0, 0.2, 2.0) * size)
				else:
					var speed: float = velocity.length()
					var stretch: float = 1.0 + minf(speed * 0.09, 1.2)
					basis = Basis(Quaternion(Vector3.UP, velocity / maxf(speed, 0.001))
							if speed > 0.01 else Quaternion.IDENTITY).scaled_local(
							Vector3(1.0 / sqrt(stretch), stretch, 1.0 / sqrt(stretch)) * size)
		multimesh.set_instance_transform(shown, Transform3D(basis, point))
		multimesh.set_instance_color(shown, color)
		multimesh.set_instance_custom_data(shown, custom)
		shown += 1
	multimesh.visible_instance_count = shown
	kind.node.visible = shown > 0


## Color de una chispa según cuánto se enfrió: blanco amarillento, naranja y rojo oscuro.
static func _ember(t: float) -> Color:
	if t < 0.3:
		return Color(8.0, 5.6, 2.2).lerp(Color(5.0, 2.1, 0.35), t / 0.3)
	if t < 0.7:
		return Color(5.0, 2.1, 0.35).lerp(Color(2.0, 0.42, 0.04), (t - 0.3) / 0.4)
	var end: float = (t - 0.7) / 0.3
	return Color(2.0, 0.42, 0.04).lerp(Color(0.35, 0.03, 0.0), end) * Color(1, 1, 1, 1.0 - end * end)
