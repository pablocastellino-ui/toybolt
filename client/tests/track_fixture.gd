extends RefCounted
## Mundo de prueba: suelo plano (o pista de prueba) y muros a pedido.

const TestTrack: GDScript = preload("res://content/tracks/test_track.gd")
const TRACK_SCENE: PackedScene = preload("res://content/tracks/test_track.tscn")
const HARD: SurfaceProperties = preload("res://content/tracks/surfaces/hard.tres")

var root: Node3D
var world: SimWorld
var track: TrackDefinition


# Suelo de 2000 x 2000 con la cara superior en y = 0 y una curva cuadrada que
# pasa por el origen hacia -Z.
static func create_flat(surface: SurfaceProperties = HARD) -> RefCounted:
	var fixture: RefCounted = new()
	var node := Node3D.new()
	fixture.set("root", node)
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	fixture.call("add_box", Vector3(0, -2, 0), Vector3(2000, 4, 2000), 0.0, surface)
	var definition := TrackDefinition.new()
	definition.curve = Curve3D.new()
	definition.curve.bake_interval = 2.0
	for point: Vector3 in [Vector3(0, 0, 0), Vector3(0, 0, -400), Vector3(400, 0, -400),
			Vector3(400, 0, 400), Vector3(0, 0, 400), Vector3(0, 0, 0)]:
		definition.curve.add_point(point)
	for index: int in 16:
		definition.spawns.append(Transform3D(Basis.IDENTITY,
				Vector3(-2.5 if index % 2 == 0 else 2.5, 0.0, 4.0 + floori(index / 2.0) * 5.0)))
	fixture.set("track", definition)
	fixture.set("world", SimWorld.new(node.get_world_3d().space))
	return fixture


static func create_test_track() -> RefCounted:
	var fixture: RefCounted = new()
	var node: TestTrack = TRACK_SCENE.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	fixture.set("root", node)
	fixture.set("track", node.build())
	fixture.set("world", node.create_world())
	return fixture


func add_box(center: Vector3, size: Vector3, yaw: float = 0.0,
		surface: SurfaceProperties = HARD) -> void:
	var body := StaticBody3D.new()
	body.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	body.set_meta(SimWorld.SURFACE_META, surface)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)


func dispose() -> void:
	root.free()
