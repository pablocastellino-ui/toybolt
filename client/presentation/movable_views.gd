extends Node3D
## Obstáculos sueltos en pantalla (RF-86), interpolados entre pasos.

const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const MovableModels: GDScript = preload("res://presentation/movable_models.gd")

## Un salto mayor entre dos pasos es una reposición: no se interpola.
const TELEPORT_DISTANCE: float = 5.0

var _source: RaceSource
var _views: Array[MeshInstance3D] = []


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	var models: MovableModels = MovableModels.new()
	for spot: MovableSpot in _source.track.movables:
		var view := MeshInstance3D.new()
		view.mesh = models.mesh_for(spot.def.id, spot.def.size)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		view.transform = Transform3D(Basis(spot.rotation), spot.position)
		add_child(view)
		_views.append(view)


func update(weight: float) -> void:
	for index: int in mini(_views.size(), _source.state.movables.size()):
		var current: MovableState = _source.state.movables[index]
		var from: MovableState = _source.previous_movable(index)
		if from.position.distance_to(current.position) > TELEPORT_DISTANCE:
			from = current
		var turn: Quaternion = _source.movable_rotation(index) \
				* from.rotation.slerp(current.rotation, weight)
		_views[index].transform = Transform3D(Basis(turn.normalized()),
				from.position.lerp(current.position, weight) + _source.movable_offset(index))
