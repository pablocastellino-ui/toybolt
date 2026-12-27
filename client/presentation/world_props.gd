extends Node3D
## Cápsulas, misiles, bandas, ráfagas, pegamento, canicas y estelas, según el estado de la carrera.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const Props: GDScript = preload("res://presentation/prop_models.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

const SmokeTrails: GDScript = preload("res://presentation/smoke_trails.gd")
const MagnetPack: GDScript = preload("res://presentation/magnet_pack.gd")

const TRAIL_PIECES: int = 7
## Vueltas de la banda sobre su eje de marcha, en radianes por segundo.
const BAND_SPIN: float = 14.0
## Flotación de las canicas suspendidas.
const BOB_HEIGHT: float = 0.18
const BOB_SPEED: float = 2.4

var _source: RaceSource
var _capsules: Array[Node3D] = []
## Las de una categoría que no corre no se muestran: nadie las alcanza.
var _reachable: Array[bool] = []
var _missiles: Dictionary[int, Node3D] = {}
var _trails: Dictionary[int, Array] = {}
var _glues: Array[Node3D] = []
var _marbles: Array[MeshInstance3D] = []
var _smoke: SmokeTrails = SmokeTrails.new()
var _time: float = 0.0
var _models: Props = Props.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	var categories: Dictionary[VehicleState.Category, bool] = {}
	for vehicle: VehicleState in _source.state.vehicles:
		categories[vehicle.category] = true
	for spot: CapsuleSpot in _source.track.capsules:
		var capsule: Node3D = _models.capsule(spot.type == CapsuleSpot.Type.REPAIR)
		capsule.position = spot.position
		add_child(capsule)
		_capsules.append(capsule)
		# Las del suelo las alcanzan los autos y las naves; las del aire, los aviones.
		_reachable.append(categories.has(VehicleState.Category.AIR) if spot.airborne
				else categories.has(VehicleState.Category.GROUND)
				or categories.has(VehicleState.Category.SPACE))
	add_child(_smoke)
	# Ocultos: compilan sus sombreadores ahora y no con el primer disparo.
	for model: Node3D in [_models.missile(), _models.puff(0.3), _models.glue(),
			_models.shot(), _models.rubber_band(), _models.marble(0), _models.marble(1),
			_models.marble(2), _models.spring(), _models.kitchen_timer(),
			MagnetPack.new(Vector3.ZERO)]:
		model.visible = false
		add_child(model)


func update(delta: float) -> void:
	_time += delta
	for index: int in _capsules.size():
		var capsule: Node3D = _capsules[index]
		capsule.visible = _reachable[index] and index < _source.state.capsule_ticks.size() \
				and _source.state.capsule_ticks[index] == 0
		capsule.rotation.y = _time * 1.5
	_update_missiles()
	_update_glues()


func _update_missiles() -> void:
	var alive: Dictionary[int, bool] = {}
	for missile: MissileState in _source.state.missiles:
		alive[missile.id] = true
		var kind: PowerupDef.Kind = _source.config.powerups[missile.powerup].kind
		if not _missiles.has(missile.id):
			var model: Node3D
			match kind:
				PowerupDef.Kind.BURST:
					model = _models.shot()
				PowerupDef.Kind.RUBBER_BAND:
					model = _models.rubber_band()
				_:
					model = _models.missile()
			add_child(model)
			_missiles[missile.id] = model
			var trail: Array = []
			# Solo el misil deja estela de tiza.
			for index: int in (TRAIL_PIECES if kind == PowerupDef.Kind.CORK_MISSILE else 0):
				var puff: MeshInstance3D = _models.puff(0.32 - index * 0.035)
				puff.position = missile.position
				add_child(puff)
				trail.append(puff)
			_trails[missile.id] = trail
		var node: Node3D = _missiles[missile.id]
		node.position = missile.position
		if absf(missile.direction.y) < 0.99:
			node.basis = Basis.looking_at(missile.direction, Vector3.UP)
			if kind == PowerupDef.Kind.RUBBER_BAND:
				node.basis *= Basis(Vector3.BACK, _time * BAND_SPIN)
		for index: int in _trails[missile.id].size():
			(_trails[missile.id][index] as Node3D).position = missile.position \
					- missile.direction * (1.4 + index * 0.8)
	for id: int in _missiles.keys():
		if alive.has(id):
			continue
		_missiles[id].queue_free()
		_missiles.erase(id)
		for puff: Node3D in _trails[id]:
			puff.queue_free()
		_trails.erase(id)


func _update_glues() -> void:
	var stains: Array[GluePatch] = []
	var clouds: Array[GluePatch] = []
	var marbles: Array[GluePatch] = []
	for patch: GluePatch in _source.state.glues:
		match _source.config.powerups[patch.powerup].kind:
			PowerupDef.Kind.SMOKE_TRAIL:
				clouds.append(patch)
			PowerupDef.Kind.MARBLES:
				marbles.append(patch)
			_:
				stains.append(patch)
	_smoke.update(clouds, _source.config)
	_update_marbles(marbles)
	while _glues.size() > stains.size():
		_glues.pop_back().queue_free()
	for index: int in stains.size():
		if index >= _glues.size():
			var model: Node3D = _models.glue()
			add_child(model)
			_glues.append(model)
		_glues[index].position = stains[index].position \
				+ Vector3.UP * (0.1 - _source.config.ground_tuning.ride_height)


# En los autos apoyan en el suelo; en aviones y naves flotan donde quedaron. El color y el giro salen
# del lugar: la misma canica no cambia aunque la lista se corra.
func _update_marbles(patches: Array[GluePatch]) -> void:
	while _marbles.size() > patches.size():
		_marbles.pop_back().queue_free()
	for index: int in patches.size():
		if index >= _marbles.size():
			var model: MeshInstance3D = _models.marble()
			add_child(model)
			_marbles.append(model)
		var patch: GluePatch = patches[index]
		var mark: int = absi(roundi(patch.position.x * 7.0) + roundi(patch.position.z * 13.0))
		var at: Vector3 = patch.position
		if _source.state.vehicles[patch.owner_id].category == VehicleState.Category.GROUND:
			at.y += Props.MARBLE_RADIUS - _source.config.ground_tuning.ride_height
		else:
			at.y += sin(_time * BOB_SPEED + mark) * BOB_HEIGHT
		var marble: MeshInstance3D = _marbles[index]
		marble.mesh = _models.marble_mesh(mark)
		marble.transform = Transform3D(Basis.from_euler(Vector3(mark * 0.7, mark * 1.9, 0.0)), at)
