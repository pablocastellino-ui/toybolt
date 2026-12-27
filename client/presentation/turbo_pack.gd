extends Node3D
## Pila turbo montada en el vehículo, con un chisporroteo corto hacia atrás. Solo se ve con turbo.

const Props: GDScript = preload("res://presentation/prop_models.gd")

## Cola de la pila respecto de su centro.
const TAIL: Vector3 = Vector3(0.0, 0.0, 0.62)

var _sparks: CPUParticles3D


func _init() -> void:
	visible = false
	var battery := MeshInstance3D.new()
	battery.mesh = Props.load_meshes()[&"Battery"]
	add_child(battery)
	_sparks = _make_sparks()
	add_child(_sparks)


func set_active(active: bool) -> void:
	if active == visible:
		return
	visible = active
	_sparks.emitting = active


func _make_sparks() -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.position = TAIL
	sparks.emitting = false
	sparks.amount = 28
	sparks.lifetime = 0.18
	# Siguen al vehículo: el chorro se mantiene corto a cualquier velocidad.
	sparks.local_coords = true
	sparks.direction = Vector3.BACK
	sparks.spread = 16.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 8.0
	sparks.gravity = Vector3(0.0, -6.0, 0.0)
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color("#FFE45C"), Color("#FD9926"), Color(0.85, 0.3, 0.05, 0)])
	sparks.color_ramp = ramp
	var material: StandardMaterial3D = Props.soft_material()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.24
	quad.material = material
	sparks.mesh = quad
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sparks
