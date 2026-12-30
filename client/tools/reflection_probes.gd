extends RefCounted
## Coloca las sondas de reflejo de una pista horneada. Solo capturan la escena horneada
## (REFLECTION_PROBE_LAYER), sin autos, cápsulas ni guía.

const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")

## Por debajo del piso, para que el fundido del borde no alcance a los autos.
const FLOOR: float = -5.0
const BLEND: float = 4.0
## Altura de la captura sobre la superficie de cada zona.
const EYE: float = 12.0


## boxes: {"from", "to", "eye"}. closed: proyecta la captura sobre la caja; solo sirve en
## interiores, donde las paredes están cerca de sus caras.
static func add(baked: Node3D, boxes: Array[Dictionary], closed: bool = true) -> void:
	for node: Node in baked.find_children("*", "GeometryInstance3D", true, false):
		if not String(node.name).begins_with("ReflectionPlane"):
			(node as GeometryInstance3D).layers |= TrackBuilder.REFLECTION_PROBE_LAYER
	for box: Dictionary in boxes:
		var from: Vector3 = box["from"]
		var to: Vector3 = box["to"]
		var probe := ReflectionProbe.new()
		probe.position = (from + to) * 0.5
		probe.size = to - from + Vector3(BLEND, 0.0, BLEND)
		probe.origin_offset = box["eye"] - probe.position
		probe.blend_distance = BLEND
		probe.box_projection = closed
		probe.max_distance = 900.0
		probe.cull_mask = TrackBuilder.REFLECTION_PROBE_LAYER
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		baked.add_child(probe, true)
