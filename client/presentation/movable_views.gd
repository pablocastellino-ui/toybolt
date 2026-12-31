extends Node3D
## Obstáculos sueltos en pantalla (RF-86), interpolados entre pasos.

const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const MovableModels: GDScript = preload("res://presentation/movable_models.gd")

## Un salto mayor entre dos pasos es una reposición: no se interpola.
const TELEPORT_DISTANCE: float = 8.0

var _source: RaceSource
var _views: Array[MeshInstance3D] = []
var _models: MovableModels = MovableModels.new()


func setup(source: RaceSource) -> void:
	_source = source


func _ready() -> void:
	for spot: MovableSpot in _source.track.movables:
		var view := MeshInstance3D.new()
		view.mesh = _models.mesh_for(spot.def.id, spot.def.size)
		# Las piezas diminutas de los montoncitos no dan sombra ni se dibujan de muy lejos.
		var litter: bool = spot.def.id.begins_with("litter_")
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if litter \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if litter:
			view.visibility_range_end = 110.0
		view.transform = Transform3D(Basis(spot.rotation), spot.position)
		add_child(view)
		_views.append(view)


func update(weight: float) -> void:
	for index: int in mini(_views.size(), _source.state.movables.size()):
		var current: MovableState = _source.state.movables[index]
		var spot: MovableSpot = _source.track.movables[index]
		# Una caja golpeada queda abollada: solo cambia la malla.
		if spot.def.id.begins_with("box_"):
			_views[index].mesh = _models.mesh_for(StringName(spot.def.id + "_dent")
					if current.moved else spot.def.id, spot.def.size)
		var from: MovableState = _source.previous_movable(index)
		if from.position.distance_to(current.position) > TELEPORT_DISTANCE:
			from = current
		var turn: Quaternion = _source.movable_rotation(index) \
				* from.rotation.slerp(current.rotation, weight)
		_views[index].transform = Transform3D(Basis(turn.normalized()),
				from.position.lerp(current.position, weight) + _source.movable_offset(index))
