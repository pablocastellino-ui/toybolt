class_name MovableSpot
extends RefCounted
## Lugar inicial de un obstáculo en la pista.

var def: MovableDef
## Centro del cuerpo en reposo.
var position: Vector3 = Vector3.ZERO
var rotation: Quaternion = Quaternion.IDENTITY
## Radio envolvente, guardado para que la fase amplia sea barata.
var radius: float = 0.0


func _init(spot_def: MovableDef = null, spot_position: Vector3 = Vector3.ZERO,
		spot_rotation: Quaternion = Quaternion.IDENTITY) -> void:
	def = spot_def
	position = spot_position
	rotation = spot_rotation
	if def != null:
		radius = MovableShape.bounding_radius(def)
