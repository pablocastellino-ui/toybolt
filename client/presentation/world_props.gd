extends Node3D
## Cápsulas, misiles y pegamento, según el estado de la carrera.

const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const Props: GDScript = preload("res://presentation/prop_models.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

const TRAIL_PIECES: int = 7

var _source: RaceSource
var _capsules: Array[Node3D] = []
var _missiles: Dictionary[int, Node3D] = {}
var _trails: Dictionary[int, Array] = {}
var _glues: Array[Node3D] = []
var _time: float = 0.0
var _models: Props = Props.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	for spot: CapsuleSpot in _source.track.capsules:
		var capsule: Node3D = _models.capsule(spot.type == CapsuleSpot.Type.REPAIR)
		capsule.position = spot.position
		add_child(capsule)
		_capsules.append(capsule)
	# Ocultos: compilan sus sombreadores ahora y no con el primer disparo.
	for model: Node3D in [_models.missile(), _models.puff(0.3), _models.glue(false),
			_models.glue(true)]:
		model.visible = false
		add_child(model)


func update(delta: float) -> void:
	_time += delta
	for index: int in _capsules.size():
		var capsule: Node3D = _capsules[index]
		capsule.visible = index < _source.state.capsule_ticks.size() \
				and _source.state.capsule_ticks[index] == 0
		capsule.rotation.y = _time * 1.5
	_update_missiles()
	_update_glues()


func _update_missiles() -> void:
	var alive: Dictionary[int, bool] = {}
	for missile: MissileState in _source.state.missiles:
		alive[missile.id] = true
		if not _missiles.has(missile.id):
			var model: Node3D = _models.missile()
			add_child(model)
			_missiles[missile.id] = model
			var trail: Array = []
			for index: int in TRAIL_PIECES:
				var puff: MeshInstance3D = _models.puff(0.32 - index * 0.035)
				puff.position = missile.position
				add_child(puff)
				trail.append(puff)
			_trails[missile.id] = trail
		var node: Node3D = _missiles[missile.id]
		node.position = missile.position
		if absf(missile.direction.y) < 0.99:
			node.basis = Basis.looking_at(missile.direction, Vector3.UP)
		for index: int in TRAIL_PIECES:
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
	var patches: Array[GluePatch] = _source.state.glues
	while _glues.size() > patches.size():
		_glues.pop_back().queue_free()
	for index: int in patches.size():
		var patch: GluePatch = patches[index]
		var track: TrackDefinition = _source.track
		var height: float = patch.position.y \
				- track.point_at(track.closest_offset(patch.position)).y
		var cloud: bool = height > 3.0
		if index >= _glues.size():
			var model: Node3D = _models.glue(cloud)
			add_child(model)
			_glues.append(model)
		elif _glues[index].get_meta(&"cloud") != cloud:
			_glues[index].queue_free()
			_glues[index] = _models.glue(cloud)
			add_child(_glues[index])
		var lift: float = 0.0 if cloud else -_source.config.ground_tuning.ride_height + 0.1
		_glues[index].position = patch.position + Vector3.UP * lift
