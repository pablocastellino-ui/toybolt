extends "res://content/tracks/track_builder.gd"
## Cocina: piso, mesa puesta y mesada, con la salida bajo la mesa. La geometría se arma
## por zonas; esta clase define los datos de carrera y la luz.

const KitchenPath: GDScript = preload("res://content/tracks/kitchen/kitchen_path.gd")
const Colors: GDScript = preload("res://content/tracks/kitchen/kitchen_colors.gd")
const Road: GDScript = preload("res://content/tracks/kitchen/kitchen_road.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")
const Props: GDScript = preload("res://content/tracks/kitchen/kitchen_props.gd")
const ArenaRamps: GDScript = preload("res://content/tracks/arena_ramps.gd")
const ArenaScatter: GDScript = preload("res://content/tracks/arena_scatter.gd")
const ThemedTrack: GDScript = preload("res://content/tracks/theme/themed_track.gd")
const CapsuleScatter: GDScript = preload("res://content/tracks/capsule_scatter.gd")
const TrackGuide: GDScript = preload("res://content/tracks/track_guide.gd")
const Layouts: GDScript = preload("res://content/tracks/kitchen/kitchen_layouts.gd")
const LooseObstacles: GDScript = preload("res://content/tracks/kitchen/kitchen_movables.gd")

## Distancias desde la salida, en unidades.
const CHECKPOINTS: Array[float] = [0.0, 280.0, 420.0, 600.0, 780.0, 960.0, 1140.0, 1330.0,
		1520.0, 1700.0, 1880.0, 2060.0, 2240.0, 2420.0, 2590.0, 2800.0, 2980.0, 3170.0,
		3340.0, 3550.0, 3740.0, 3930.0, 4120.0, 4310.0]
const CAPSULE_SEED: int = 14
## Tramos de la vuelta entre los que se reparten las cápsulas y proporción fuera de la calzada.
const CAPSULE_CELLS: int = 40
const CAPSULE_OUTSIDE: float = 0.4
const REPAIRS_PER_LAP: int = 2
## Tramos aptos para obstáculos sueltos (RF-86): rectas o curvas abiertas, sin rampas ni las
## 80 u que siguen a una rampa o a la salida. Distancias desde la salida.
const LOOSE_ZONES: Array[Dictionary] = [
	{"from": 90.0, "to": 165.0, "zone": "floor"},
	{"from": 776.0, "to": 838.0, "zone": "floor"},
	{"from": 938.0, "to": 1002.0, "zone": "floor"},
	{"from": 1100.0, "to": 1178.0, "zone": "floor"},
	{"from": 1318.0, "to": 1394.0, "zone": "floor"},
	{"from": 1750.0, "to": 1980.0, "zone": "table"},
	{"from": 2120.0, "to": 2380.0, "zone": "table"},
	{"from": 2524.0, "to": 2610.0, "zone": "table"},
	{"from": 2745.0, "to": 2870.0, "zone": "table"},
	{"from": 2995.0, "to": 3050.0, "zone": "bridge"},
	{"from": 3225.0, "to": 3420.0, "zone": "counter"},
	{"from": 4345.0, "to": 4420.0, "zone": "floor"},
]
## Sin barandas, un vehículo puede alejarse bastante y seguir contando controles.
const GATE_HALF_WIDTH: float = 28.0
const CORRIDOR_HALF_WIDTH: float = 28.0
## Una caída mayor que esta por debajo de la pista termina en choque contra el suelo.
const FALL_DEPTH: float = 9.0
## Escena visual con la luz horneada (tools/bake_track.ps1). Se carga con load() y solo en
## el cliente: el servidor no lleva arte.
const AMBIENCE: String = "res://presentation/kitchen_ambience.gd"
## La original guarda sus mallas aparte; los otros recorridos, dentro de una escena binaria.
const BAKED_SCENE: String = "res://content/tracks/kitchen/kitchen_baked.tscn"
const BAKED_LAYOUT: String = "res://content/tracks/%s/%s_baked.scn"
## Ajustes de dibujo (tonos, resplandor, niebla, sombras y agua); también solo en el cliente.
const RENDER_FIXER: String = "res://presentation/render_pipeline_fixer.gd"
## La madera y la piedra claras al sol lavan la guía (RF-85).
const GUIDE_CONTRAST: float = 1.4
## Sol de ventana, con penumbra ancha, y rebote de luz en pantalla.
const RENDER_OVERRIDES: Dictionary = {"sun_size": 1.5, "sun_blur": 1.5, "ssil": true}


@export var track_id: String = "kitchen"

## Trazado de este recorrido (kitchen_layouts.gd).
var layout: Dictionary = {}
## Datos de la arena (kitchen_arena.json); vacío en las carreras.
var arena_data: Dictionary = {}


static func baked_path(id: String) -> String:
	return BAKED_SCENE if id == "kitchen" else BAKED_LAYOUT % [id, id]


func ramps() -> Array[Dictionary]:
	return layout["ramps"]


func _populate() -> void:
	definition.environment = "kitchen"
	if track_id.ends_with("_arena"):
		_populate_arena()
		return
	layout = Layouts.of(track_id)
	definition.curve = KitchenPath.create(layout["vertices"])
	definition.half_width = Road.HALF_WIDTH
	definition.corridor_half_width = CORRIDOR_HALF_WIDTH
	definition.gate_half_width = GATE_HALF_WIDTH
	definition.corridor_min_height = 4.0
	definition.corridor_max_height = 42.0
	definition.fall_depth = FALL_DEPTH
	definition.prepare()
	Road.build(self, layout["ramps"], layout["zones"])
	Room.build(self)
	Table.build(self)
	Counter.build(self)
	Props.build(self)
	if track_id == "kitchen":
		place_checkpoints(_fractions(CHECKPOINTS, definition.length()))
	else:
		spread_checkpoints()
	place_spawns()
	var world: SimWorld = create_world()
	CapsuleScatter.build(definition, world, CAPSULE_SEED, CAPSULE_CELLS, CAPSULE_OUTSIDE,
			REPAIRS_PER_LAP)
	LooseObstacles.build(definition, world, layout.get("loose", LOOSE_ZONES))


# Arena de batalla (RF-101): la habitación entera, sin calzada, puentes, saltos ni guía.
func _populate_arena() -> void:
	arena_data = (load(ThemedTrack.data_path(track_id)) as JSON).data
	var none: Array[Dictionary] = []
	layout = {"ramps": none, "start_sector": Layouts.of("kitchen")["start_sector"]}
	definition.arena = Rect2(Room.WEST, Room.NORTH, Room.EAST - Room.WEST,
			Room.SOUTH - Room.NORTH).grow(-ThemedTrack.ARENA_MARGIN)
	definition.curve = ArenaScatter.loop(definition.arena)
	definition.half_width = Road.HALF_WIDTH
	definition.corridor_half_width = definition.arena.size.length()
	definition.gate_half_width = definition.arena.size.length()
	definition.corridor_min_height = 4.0
	definition.corridor_max_height = 42.0
	definition.fall_depth = INF
	definition.prepare()
	Room.build(self)
	Table.build(self)
	Counter.build(self)
	Props.build(self)
	ArenaRamps.add_collision(self, arena_data["ramps"])
	var kinds: Array[String] = []
	for zone_kinds: Array in LooseObstacles.KINDS.values():
		for kind: String in zone_kinds:
			if not kinds.has(kind):
				kinds.append(kind)
	ArenaScatter.build(definition, create_world(), arena_data["ramps"], CAPSULE_SEED, kinds)


static func _fractions(offsets: Array[float], length: float) -> Array[float]:
	var result: Array[float] = []
	for offset: float in offsets:
		result.append(offset / length)
	return result


## Cambia las mallas armadas por código por la escena horneada, que trae sus luces, y agrega
## la guía virtual. Las colisiones quedan.
func add_lighting() -> void:
	if not ResourceLoader.exists(baked_path(track_id)):
		add_lights(self)
		_add_guide()
		_fix_rendering()
		return
	for child: Node in get_children():
		if child is GeometryInstance3D:
			remove_child(child)
			child.free()
	var baked: Node = (load(baked_path(track_id)) as PackedScene).instantiate()
	add_child(baked)
	_add_guide()
	_add_ambience(baked)
	_fix_rendering()


func _fix_rendering() -> void:
	var fixer: Node = (load(RENDER_FIXER) as GDScript).new()
	fixer.name = "RenderFixer"
	add_child(fixer)
	fixer.call(&"apply", self, RENDER_OVERRIDES)


# Luz de ventana que varía, sensores en los labios y recorrido de cámara. Con load(): el
# servidor no lleva la presentación.
func _add_ambience(baked: Node) -> void:
	var ambience: Node3D = (load(AMBIENCE) as GDScript).new()
	ambience.name = "Ambience"
	for light: Node in baked.find_children("*", "DirectionalLight3D", false, false):
		if (light as Light3D).light_bake_mode == Light3D.BAKE_DYNAMIC:
			ambience.set("sun", light)
	var lips: Array[Node3D] = []
	for ramp: Dictionary in ramps():
		var lip := Marker3D.new()
		var offset: float = Road.ramp_start(definition, ramp) + float(ramp["length"])
		lip.transform = Transform3D(heading_at(offset), at(offset, ramp["lateral"], ramp["height"]))
		add_child(lip)
		lips.append(lip)
	ambience.set("lips", lips)
	var path := Path3D.new()
	path.curve = definition.curve
	add_child(path)
	ambience.set("tour_path", path)
	add_child(ambience)


func _add_guide() -> void:
	if definition.is_arena():
		return
	var marks: Array[Dictionary] = []
	for ramp: Dictionary in ramps():
		var placed: Dictionary = ramp.duplicate()
		placed["start"] = Road.ramp_start(definition, ramp)
		marks.append(placed)
	TrackGuide.new().build(self, marks, GUIDE_CONTRAST)


## Mañana cálida (4.500 K) desde la ventana del este, con relleno suave.
func add_lights(parent: Node3D) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#B9C4CC")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.8, 0.84)
	environment.ambient_light_energy = 0.42
	# El cielo no se ve: solo da reflejos al cromo y al plástico.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#CBD3DA")
	sky_material.sky_horizon_color = Color("#E8E2D6")
	sky_material.ground_bottom_color = Color("#7A6A58")
	sky_material.ground_horizon_color = Color("#CFC8BA")
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	parent.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 62.0, 0.0)
	sun.light_color = Color(1.0, 0.89, 0.77)
	sun.light_energy = 1.6
	# El rebote no crece tanto como el sol: así se marcan las sombras.
	sun.light_indirect_energy = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	# Indirecta horneada; directa y sombras en tiempo real, también sobre los autos.
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	parent.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, -120.0, 0.0)
	fill.light_color = Color(0.8, 0.86, 1.0)
	fill.light_energy = 0.15
	fill.light_bake_mode = Light3D.BAKE_STATIC
	parent.add_child(fill)
	_add_lamps(parent)


# Lámparas cálidas, solo horneadas: los autos toman su color de las sondas.
func _add_lamps(parent: Node3D) -> void:
	for x: float in Counter.CABINETS:
		var spot := SpotLight3D.new()
		spot.name = "CabinetLamp"
		spot.position = Vector3(x, Counter.TOP + Counter.CABINET_LIFT - 0.8, -206.0)
		spot.rotation_degrees = Vector3(-75.0, 180.0, 0.0)
		spot.spot_range = 45.0
		spot.spot_angle = 70.0
		spot.light_color = Colors.GLOW_COUNTER
		spot.light_energy = 7.0
		spot.light_bake_mode = Light3D.BAKE_STATIC
		parent.add_child(spot, true)
	var lamp := OmniLight3D.new()
	lamp.name = "TableLamp"
	lamp.position = Table.LAMP + Vector3.DOWN * 1.8
	lamp.omni_range = 90.0
	lamp.light_color = Colors.GLOW_TABLE
	lamp.light_energy = 2.0
	lamp.light_bake_mode = Light3D.BAKE_STATIC
	parent.add_child(lamp)
