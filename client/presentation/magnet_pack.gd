extends Node3D
## Imán invertido montado en el vehículo, con aros azules que salen hacia afuera mientras protege.
## El nodo va en el centro del vehículo; solo se ve con el imán activo.

const Props: GDScript = preload("res://presentation/prop_models.gd")

const FIELD_COLOR: Color = Color("#146ACB")
const RINGS: int = 3
const RING_SECONDS: float = 0.9
const RING_RADIUS: Vector2 = Vector2(1.1, 3.4)
## Los aros salen a la altura de los ejes.
const RING_HEIGHT: float = -0.4
## Sube para quedar encima de la pila turbo cuando coinciden.
const STACK_HEIGHT: float = 0.46

## Los comparten todos los vehículos.
static var _ring_mesh: TorusMesh

var _magnet: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _mount: Vector3 = Vector3.ZERO
var _time: float = 0.0


func _init(mount: Vector3) -> void:
	visible = false
	_mount = mount
	_magnet = MeshInstance3D.new()
	_magnet.mesh = Props.load_meshes()[&"Magnet"]
	_magnet.position = mount
	add_child(_magnet)
	for index: int in RINGS:
		var ring := MeshInstance3D.new()
		ring.mesh = _ring()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)


## `stacked`: hay una pila turbo en el mismo soporte.
func update(active: bool, stacked: bool, delta: float) -> void:
	visible = active
	if not active:
		_time = 0.0
		return
	_time += delta
	_magnet.position = _mount + Vector3.UP * (STACK_HEIGHT if stacked else 0.0)
	for index: int in RINGS:
		var t: float = fposmod(_time / RING_SECONDS + float(index) / RINGS, 1.0)
		var radius: float = lerpf(RING_RADIUS.x, RING_RADIUS.y, t)
		_rings[index].transform = Transform3D(Basis.from_scale(Vector3(radius, radius, radius)),
				Vector3(0.0, RING_HEIGHT, 0.0))
		_rings[index].transparency = smoothstep(0.2, 1.0, t)


static func _ring() -> TorusMesh:
	if _ring_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(FIELD_COLOR, 0.75)
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.95
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 40
		_ring_mesh.ring_segments = 6
		_ring_mesh.material = material
	return _ring_mesh
