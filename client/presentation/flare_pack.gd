extends Node3D
## Lanzabengalas montado en el vehículo: mientras protege, salen bengalas incandescentes con humo
## hacia los costados. El nodo va en el centro del vehículo; solo se ve con las contramedidas.

const Props: GDScript = preload("res://presentation/prop_models.gd")

const FLARE_COLOR: Color = Color(6.0, 3.6, 1.2)
## Sube para quedar encima del cohete cuando coinciden.
const STACK_HEIGHT: float = 0.46

var _launcher: MeshInstance3D
var _emitters: Array[CPUParticles3D] = []
var _mount: Vector3 = Vector3.ZERO


func _init(mount: Vector3) -> void:
	visible = false
	_mount = mount
	_launcher = MeshInstance3D.new()
	_launcher.mesh = Props.load_meshes()[&"FlareLauncher"]
	_launcher.position = mount
	add_child(_launcher)
	for side: float in [-1.0, 1.0]:
		_add_emitter(side, 7, 0.55, 0.42, FLARE_COLOR, Vector3(0.0, -7.0, 0.0), 1.0)
		_add_emitter(side, 16, 0.9, 0.55, Color(0.75, 0.74, 0.72, 0.25), Vector3(0.0, 1.0, 0.0), 2.0)


## `stacked`: hay un cohete impulsor en el mismo soporte.
func update(active: bool, stacked: bool, _delta: float) -> void:
	if active != visible:
		visible = active
		for emitter: CPUParticles3D in _emitters:
			emitter.emitting = active
	if active:
		_launcher.position = _mount + Vector3.UP * (STACK_HEIGHT if stacked else 0.0)


func _add_emitter(side: float, amount: int, lifetime: float, size: float, color: Color,
		gravity: Vector3, grow: float) -> void:
	var emitter := CPUParticles3D.new()
	emitter.position = _mount + Vector3(side * 0.45, 0.1, 0.0)
	emitter.emitting = false
	emitter.amount = amount
	emitter.lifetime = lifetime
	# Quedan atrás, marcando el recorrido.
	emitter.local_coords = false
	emitter.direction = Vector3(side, 0.45, 0.25).normalized()
	emitter.spread = 14.0
	emitter.initial_velocity_min = 7.0
	emitter.initial_velocity_max = 10.0
	emitter.damping_min = 4.0
	emitter.damping_max = 6.0
	emitter.gravity = gravity
	var curve := Curve.new()
	curve.max_value = grow
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, grow if grow > 1.0 else 0.3))
	emitter.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	emitter.color_ramp = fade
	var material: StandardMaterial3D = Props.soft_material()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	emitter.mesh = quad
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	_emitters.append(emitter)
