extends "res://content/tracks/track_builder.gd"
## Cocina: piso, mesa puesta y mesada, con la salida bajo la mesa. La geometría se arma
## por zonas; esta clase define los datos de carrera y la luz.

const KitchenPath: GDScript = preload("res://content/tracks/kitchen/kitchen_path.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")
const Props: GDScript = preload("res://content/tracks/kitchen/kitchen_props.gd")

## Distancias desde la salida, en unidades.
const CHECKPOINTS: Array[float] = [0.0, 180.0, 380.0, 560.0, 760.0, 920.0, 1060.0, 1180.0,
		1380.0, 1540.0, 1720.0, 1900.0, 2060.0]
const CAPSULE_ROWS: Array[float] = [110.0, 420.0, 720.0, 990.0, 1345.0, 1560.0, 1860.0]
const REPAIRS: Array[float] = [610.0, 1150.0]
## Una caída mayor que esta por debajo de la pista hace reaparecer.
const FALL_DEPTH: float = 9.0


func _populate() -> void:
	definition.curve = KitchenPath.create()
	definition.half_width = Road.HALF_WIDTH
	definition.corridor_half_width = Road.HALF_WIDTH
	definition.fall_depth = FALL_DEPTH
	definition.prepare()
	Road.build(self)
	Room.build(self)
	Table.build(self)
	Counter.build(self)
	Props.build(self)
	var length: float = definition.length()
	place_race_points(_fractions(CHECKPOINTS, length), _fractions(CAPSULE_ROWS, length),
			_fractions(REPAIRS, length), [-4.0, 0.0, 4.0])
	place_spawns()


static func _fractions(offsets: Array[float], length: float) -> Array[float]:
	var result: Array[float] = []
	for offset: float in offsets:
		result.append(offset / length)
	return result


## Mañana cálida (4.500 K) desde la ventana del este, con relleno suave.
func add_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#B9C4CC")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.84)
	environment.ambient_light_energy = 0.52
	# El cielo no se ve: solo da reflejos al cromo y al plástico.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#CBD3DA")
	sky_material.sky_horizon_color = Color("#E8E2D6")
	sky_material.ground_bottom_color = Color("#7A6A58")
	sky_material.ground_horizon_color = Color("#CFC8BA")
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.18
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 62.0, 0.0)
	sun.light_color = Color(1.0, 0.89, 0.77)
	sun.light_energy = 0.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, -120.0, 0.0)
	fill.light_color = Color(0.8, 0.86, 1.0)
	fill.light_energy = 0.22
	add_child(fill)
