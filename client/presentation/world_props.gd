extends Node3D
## Cápsulas, proyectiles, bombas, napalm, minas y humo, según el estado de la carrera.

const Props: GDScript = preload("res://presentation/prop_models.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

const SmokeTrails: GDScript = preload("res://presentation/smoke_trails.gd")
const FlarePack: GDScript = preload("res://presentation/flare_pack.gd")
const EffectMeshes: GDScript = preload("res://presentation/effect_meshes.gd")

## Arenas: aparición de una cápsula (RF-105) y su destello.
signal capsule_appeared(at: Vector3)

const APPEAR_SECONDS: float = 0.45
const GLINTS: int = 6
const GLINT_REACH: float = 2.6
const GLINT_COLOR: Color = Color(1.0, 0.92, 0.6, 0.45)
const TRAIL_PIECES: int = 7
## Flotación de las minas suspendidas.
const BOB_HEIGHT: float = 0.18
const BOB_SPEED: float = 2.4
## Alto de la mina, para centrarla cuando flota.
const MINE_HALF_HEIGHT: float = 0.14
const MINE_SCALE: float = 1.25
## Parpadeos del LED por segundo y luz encendido y apagado.
const BLINK_RATE: float = 2.5
const BLINK_ENERGY: Vector2 = Vector2(0.2, 6.0)
## Lenguas de fuego por charco.
const FLAMES: int = 6
const FLAME_SPEED: float = 1.1
const MARKER_RADIUS: float = 4.0
## Hasta dónde se busca el suelo bajo una bomba.
const MARKER_REACH: float = 70.0
const FLASH_SECONDS: float = 0.06
const FLASHES: int = 8
const MUZZLE: Vector3 = Vector3(0.0, 0.5, -1.9)

var _source: RaceSource
## En una arena hay cientos de lugares y pocas cápsulas: solo tienen nodo las visibles.
var _arena: bool = false
var _active: Dictionary[int, Node3D] = {}
## Nodos libres, por si son de reparación.
var _idle: Dictionary[bool, Array] = {false: [], true: []}
## Edad de las que están apareciendo.
var _appearing: Dictionary[int, float] = {}
var _glints: Array[MeshInstance3D] = []
var _glint_ages: PackedFloat32Array = PackedFloat32Array()
var _next_glint: int = 0
var _started: bool = false
var _capsules: Array[Node3D] = []
## Las de una categoría que no corre no se muestran: nadie las alcanza.
var _reachable: Array[bool] = []
var _missiles: Dictionary[int, Node3D] = {}
var _trails: Dictionary[int, Array] = {}
var _markers: Dictionary[int, Node3D] = {}
var _scorches: Array[Node3D] = []
var _mines: Array[Node3D] = []
var _fire: MultiMeshInstance3D
var _flashes: Array[Node3D] = []
var _flash_left: PackedFloat32Array = PackedFloat32Array()
var _next_flash: int = 0
var _mine_light: StandardMaterial3D
var _smoke: SmokeTrails = SmokeTrails.new()
var _time: float = 0.0
var _models: Props = Props.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	var categories: Dictionary[VehicleState.Category, bool] = {}
	for vehicle: VehicleState in _source.state.vehicles:
		categories[vehicle.category] = true
	_arena = _source.track.is_arena()
	for spot: CapsuleSpot in _source.track.capsules:
		# Las del suelo las alcanzan los autos y las naves; las del aire, los aviones y las naves.
		_reachable.append(categories.has(VehicleState.Category.SPACE)
				or categories.has(VehicleState.Category.AIR if spot.airborne
				else VehicleState.Category.GROUND))
		if _arena:
			continue
		var capsule: Node3D = _models.capsule(spot.type == CapsuleSpot.Type.REPAIR)
		capsule.position = spot.position
		add_child(capsule)
		_capsules.append(capsule)
	if _arena:
		_make_glints()
		# Ocultas, por lo mismo que los modelos de abajo.
		for repair: bool in [false, true]:
			var spare: Node3D = _models.capsule(repair)
			spare.visible = false
			add_child(spare)
			_idle[repair].append(spare)
	add_child(_smoke)
	_fire = _make_fire()
	add_child(_fire)
	for index: int in FLASHES:
		var flash := Node3D.new()
		var fire: MeshInstance3D = _models.flame(0.3, 1.0)
		fire.rotation.x = -PI * 0.5
		flash.add_child(fire)
		flash.visible = false
		add_child(flash)
		_flashes.append(flash)
		_flash_left.append(0.0)
	_mine_light = _models.material_of(&"Mine", Props.MINE_LIGHT)
	# Ocultos: compilan sus sombreadores ahora y no con el primer disparo.
	for model: Node3D in [_models.guided_missile(), _models.puff(0.3), _models.scorch(1.0),
			_models.tracer(), _models.cannon_shell(), _models.bomb(), _models.mine(),
			_models.bomb_marker(1.0), _models.jump_jet(), _models.emp_coil(),
			_models.armor_plate(), FlarePack.new(Vector3.ZERO)]:
		model.visible = false
		add_child(model)


func update(delta: float) -> void:
	_time += delta
	for index: int in _capsules.size():
		var capsule: Node3D = _capsules[index]
		capsule.visible = _reachable[index] and index < _source.state.capsule_ticks.size() \
				and _source.state.capsule_ticks[index] == 0
		capsule.rotation.y = _time * 1.5
	if _arena:
		_update_arena_capsules(delta)
	for index: int in _flashes.size():
		_flash_left[index] -= delta
		_flashes[index].visible = _flash_left[index] > 0.0
	_update_missiles()
	_update_hazards()


# Recorre los estados (barato) y solo toca los nodos de las cápsulas que hay.
func _update_arena_capsules(delta: float) -> void:
	var ticks: PackedInt32Array = _source.state.capsule_ticks
	for index: int in mini(ticks.size(), _reachable.size()):
		var shown: bool = ticks[index] == 0 and _reachable[index]
		if shown == _active.has(index):
			continue
		if shown:
			_show_capsule(index)
		else:
			var gone: Node3D = _active[index]
			gone.visible = false
			_idle[_source.track.capsules[index].type == CapsuleSpot.Type.REPAIR].append(gone)
			_active.erase(index)
			_appearing.erase(index)
	_started = true
	for index: int in _active:
		_active[index].rotation.y = _time * 1.5
	for index: int in _appearing.keys():
		_appearing[index] += delta
		var t: float = minf(_appearing[index] / APPEAR_SECONDS, 1.0)
		# Crece, se pasa un poco y se asienta.
		_active[index].scale = Vector3.ONE * maxf(0.01, t + sin(t * PI) * 0.35)
		if t >= 1.0:
			_appearing.erase(index)
	for index: int in _glints.size():
		_glint_ages[index] += delta
		var t: float = _glint_ages[index] / APPEAR_SECONDS
		_glints[index].visible = t < 1.0
		if t < 1.0:
			_glints[index].scale = Vector3.ONE * lerpf(0.4, GLINT_REACH, ease(t, 0.4))
			_glints[index].transparency = t


func _show_capsule(index: int) -> void:
	var spot: CapsuleSpot = _source.track.capsules[index]
	var repair: bool = spot.type == CapsuleSpot.Type.REPAIR
	var capsule: Node3D
	if _idle[repair].is_empty():
		capsule = _models.capsule(repair)
		add_child(capsule)
	else:
		capsule = _idle[repair].pop_back()
	capsule.position = spot.position
	capsule.scale = Vector3.ONE
	capsule.visible = true
	_active[index] = capsule
	# Las del comienzo ya están: no aparecen.
	if not _started:
		return
	_appearing[index] = 0.0
	capsule.scale = Vector3.ONE * 0.01
	_glints[_next_glint].position = spot.position
	_glint_ages[_next_glint] = 0.0
	_next_glint = (_next_glint + 1) % GLINTS
	capsule_appeared.emit(spot.position)


func _make_glints() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = GLINT_COLOR
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	sphere.material = material
	for index: int in GLINTS:
		var glint := MeshInstance3D.new()
		glint.mesh = sphere
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glint.visible = false
		add_child(glint)
		_glints.append(glint)
		_glint_ages.append(APPEAR_SECONDS)


func _update_missiles() -> void:
	var alive: Dictionary[int, bool] = {}
	for missile: MissileState in _source.state.missiles:
		alive[missile.id] = true
		var kind: PowerupDef.Kind = _source.config.powerups[missile.powerup].kind
		if not _missiles.has(missile.id):
			_add_missile(missile, kind)
		var node: Node3D = _missiles[missile.id]
		node.position = missile.position
		if absf(missile.direction.y) < 0.99:
			node.basis = Basis.looking_at(missile.direction, Vector3.UP)
		else:
			node.basis = Basis.looking_at(missile.direction, Vector3.FORWARD)
		for index: int in _trails[missile.id].size():
			(_trails[missile.id][index] as Node3D).position = missile.position \
					- missile.direction * (1.6 + index * 0.8)
		if _markers.has(missile.id):
			_markers[missile.id].visible = missile.position.y > _markers[missile.id].position.y
			var pulse: float = 1.0 + 0.08 * sin(_time * 14.0)
			_markers[missile.id].scale = Vector3(MARKER_RADIUS * pulse, 1.0, MARKER_RADIUS * pulse)
	for id: int in _missiles.keys():
		if alive.has(id):
			continue
		_missiles[id].queue_free()
		_missiles.erase(id)
		for puff: Node3D in _trails[id]:
			puff.queue_free()
		_trails.erase(id)
		if _markers.has(id):
			_markers[id].queue_free()
			_markers.erase(id)


func _add_missile(missile: MissileState, kind: PowerupDef.Kind) -> void:
	var model: Node3D
	match kind:
		PowerupDef.Kind.MACHINE_GUN:
			model = _models.tracer()
			_muzzle_flash(missile)
		PowerupDef.Kind.CANNON:
			model = _models.cannon_shell()
		PowerupDef.Kind.AIRSTRIKE:
			model = _models.bomb()
			_add_marker(missile)
		_:
			model = _models.guided_missile()
	add_child(model)
	_missiles[missile.id] = model
	var trail: Array = []
	# Solo el misil deja estela de humo.
	for index: int in (TRAIL_PIECES if kind == PowerupDef.Kind.GUIDED_MISSILE else 0):
		var puff: MeshInstance3D = _models.puff(0.2 + index * 0.035)
		puff.position = missile.position
		add_child(puff)
		trail.append(puff)
	_trails[missile.id] = trail


# La bomba cae a plomo: el aviso queda donde toque el suelo, o el techo que la detenga.
func _add_marker(missile: MissileState) -> void:
	var hit: SimHit = _source.world.raycast(missile.position,
			missile.position + Vector3.DOWN * MARKER_REACH)
	if not hit.hit:
		return
	var marker: MeshInstance3D = _models.bomb_marker(MARKER_RADIUS)
	marker.position = hit.position + Vector3.UP * 0.12
	add_child(marker)
	_markers[missile.id] = marker


func _muzzle_flash(missile: MissileState) -> void:
	var owner: VehicleState = _source.state.vehicles[missile.owner_id]
	var flash: Node3D = _flashes[_next_flash]
	_flash_left[_next_flash] = FLASH_SECONDS
	_next_flash = (_next_flash + 1) % FLASHES
	var turn := Basis(owner.rotation)
	flash.transform = Transform3D(turn, owner.position + turn * MUZZLE)
	flash.visible = true


func _update_hazards() -> void:
	var fires: Array[HazardPatch] = []
	var clouds: Array[HazardPatch] = []
	var mines: Array[HazardPatch] = []
	for patch: HazardPatch in _source.state.hazards:
		match _source.config.powerups[patch.powerup].kind:
			PowerupDef.Kind.SMOKE_SCREEN:
				clouds.append(patch)
			PowerupDef.Kind.MINES:
				mines.append(patch)
			_:
				fires.append(patch)
	_smoke.update(clouds, _source.config)
	_update_fires(fires)
	_update_mines(mines)


func _update_fires(patches: Array[HazardPatch]) -> void:
	while _scorches.size() > patches.size():
		_scorches.pop_back().queue_free()
	var multimesh: MultiMesh = _fire.multimesh
	var shown: int = 0
	for index: int in patches.size():
		var patch: HazardPatch = patches[index]
		var def: PowerupDef = _source.config.powerups[patch.powerup]
		if index >= _scorches.size():
			var model: MeshInstance3D = _models.scorch(def.radius * 1.25)
			add_child(model)
			_scorches.append(model)
		var ground: Vector3 = patch.position \
				+ Vector3.UP * (0.06 - _source.config.ground_tuning.ride_height)
		_scorches[index].position = ground
		# Prende al caer y se consume al final.
		var strength: float = minf(1.0, minf(patch.age_ticks / 20.0,
				(def.duration_ticks - patch.age_ticks) / 90.0))
		var seed: float = roundf(patch.position.x) * 1.7 + roundf(patch.position.z) * 2.3
		for flame: int in FLAMES:
			if shown >= multimesh.instance_count or strength <= 0.0:
				break
			var phase: float = fposmod(_time * FLAME_SPEED + flame * 0.618 + seed, 1.0)
			var around: float = seed + TAU * flame / FLAMES
			var reach: float = def.radius * (0.15 if flame == 0 else 0.62)
			var size: float = lerpf(1.3, 2.3, sin(phase * PI)) * (1.35 if flame == 0 else 1.0)
			multimesh.set_instance_transform(shown, Transform3D(Basis.from_scale(
					Vector3.ONE * size), ground + Vector3(cos(around) * reach,
					size * 0.32 + phase * 0.5, sin(around) * reach)))
			multimesh.set_instance_color(shown, Color(1.0 - phase * 0.45, 1.0, 1.0,
					strength * sin(phase * PI)))
			multimesh.set_instance_custom_data(shown, Color(lerpf(0.04, 0.3, phase),
					sin(seed + flame) * 0.4, size * 0.3, 0.0))
			shown += 1
	multimesh.visible_instance_count = shown
	_fire.visible = shown > 0


# En los autos apoyan en el suelo; en aviones y naves flotan donde quedaron.
func _update_mines(patches: Array[HazardPatch]) -> void:
	while _mines.size() > patches.size():
		_mines.pop_back().queue_free()
	for index: int in patches.size():
		if index >= _mines.size():
			var model: Node3D = _models.mine()
			add_child(model)
			_mines.append(model)
		var patch: HazardPatch = patches[index]
		var mark: float = roundf(patch.position.x * 7.0) + roundf(patch.position.z * 13.0)
		var at: Vector3 = patch.position
		if _source.state.vehicles[patch.owner_id].category == VehicleState.Category.GROUND:
			at.y -= _source.config.ground_tuning.ride_height
		else:
			at.y += sin(_time * BOB_SPEED + mark) * BOB_HEIGHT - MINE_HALF_HEIGHT
		_mines[index].transform = Transform3D(Basis(Vector3.UP, mark * 1.9)
				.scaled(Vector3.ONE * MINE_SCALE), at)
	# Comparten material: titilan juntas.
	if _mine_light != null:
		_mine_light.emission_enabled = true
		_mine_light.emission = Color(1.0, 0.08, 0.04)
		_mine_light.emission_energy_multiplier = BLINK_ENERGY.y \
				if fposmod(_time * BLINK_RATE, 1.0) < 0.35 else BLINK_ENERGY.x


func _make_fire() -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = EffectMeshes.cloud(true, 2)
	multimesh.instance_count = Hazards.MAX_PATCHES * FLAMES
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	return node
