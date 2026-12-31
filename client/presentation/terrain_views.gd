extends Node3D
## Terreno sorpresa en pantalla: charcos, barro, lomas y cartones, salpicaduras, polvo,
## sonido y ruedas sucias. Los montoncitos y las cajas son sueltos: los dibuja
## movable_views.gd. Solo presentación: lee el estado. Todo se crea al empezar.

const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const RaceVehicles: GDScript = preload("res://presentation/race_vehicles.gd")
const VehicleView: GDScript = preload("res://presentation/vehicle_view.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Looks: GDScript = preload("res://content/tracks/terrain_looks.gd")
const PuddleShader: Shader = preload("res://presentation/puddle.gdshader")
const MudShader: Shader = preload("res://presentation/mud.gdshader")
const DirtShader: Shader = preload("res://presentation/dirt_overlay.gdshader")
const TerrainMeshes: GDScript = preload("res://presentation/terrain_meshes.gd")

## Lo que cambia entre aspectos. water: lámina de charco. color: varios tonos se reparten.
const STYLES: Dictionary[StringName, Dictionary] = {
	&"water": {"water": true, "color": [Color(0.07, 0.09, 0.1)], "body": 1.2,
			"spray": Color(0.8, 0.88, 0.95, 0.6)},
	&"milk": {"water": true, "color": [Color(0.9, 0.88, 0.82)], "body": 1.9,
			"spray": Color(0.96, 0.95, 0.9, 0.8)},
	&"mud": {"color": [Color(0.29, 0.18, 0.09)], "wet": 0.1, "dry": 0.65, "height": 0.16},
	&"wet_soil": {"color": [Color(0.33, 0.23, 0.14)], "wet": 0.3, "dry": 0.85, "height": 0.13},
	&"dough": {"color": [Color(0.76, 0.66, 0.47)], "wet": 0.25, "dry": 0.85, "height": 0.18},
	&"tempera": {"color": [Color(0.42, 0.12, 0.5), Color(0.06, 0.2, 0.65),
			Color(0.06, 0.45, 0.16)], "wet": 0.08, "dry": 0.3, "height": 0.08},
	&"plasticine": {"color": [Color(0.85, 0.35, 0.04), Color(0.4, 0.1, 0.5)], "wet": 0.35,
			"dry": 0.6, "height": 0.2},
	&"gel": {"color": [Color(0.2, 0.65, 0.75)], "wet": 0.03, "dry": 0.12, "height": 0.14,
			"opacity": 0.8},
	&"grease": {"color": [Color(0.06, 0.05, 0.02)], "wet": 0.05, "dry": 0.25, "height": 0.04},
}

## Sobre la lámina de colisión, para no parpadear con el piso.
const PUDDLE_HEIGHT: float = 0.05
const MUD_HEIGHT: float = 0.04
## Franja mojada o salpicada que pasa del borde: dentro de la tolerancia de la colisión.
const RIM: float = 0.3
const SEGMENTS: int = 48
## Los pegotes, debajo de la guía virtual; el agua, encima: si no, parece una sombra (RF-113).
const PRIORITY: int = -1
const WATER_PRIORITY: int = -9
const DIRT_SECONDS: float = 6.0
## Velocidad desde la que se salpica y desde la que una nave levanta agua o polvo.
const SPLASH_SPEED: float = 6.0
const WASH_SPEED: float = 35.0
const WASH_HEIGHT: float = 5.0
const SPLASH_RATE: float = 18.0
## Hasta dónde se oyen y se ven las salpicaduras, desde la cámara.
const REACH: float = 75.0
const SOUND_REACH: float = 30.0
const WARMUP_FRAMES: int = 3

var _source: RaceSource
var _vehicles: RaceVehicles
var _effects: Effects
var _audio: AudioDirector
## Aspecto de cada pieza, en el orden de track.terrain.
var _styles: Array[StringName] = []
var _colors: Array[Color] = []
var _materials: Dictionary[String, ShaderMaterial] = {}
## Por vehículo: pieza que pisa (-1 ninguna), espera entre salpicaduras, suciedad que queda,
## material encima y si está puesto.
var _inside: PackedInt32Array = PackedInt32Array()
var _wait: PackedFloat32Array = PackedFloat32Array()
var _dirt: PackedFloat32Array = PackedFloat32Array()
var _overlays: Array[ShaderMaterial] = []
var _worn: Array[bool] = []
var _noise: FastNoiseLite = FastNoiseLite.new()
var _warmup: int = WARMUP_FRAMES
var _warmers: Array[Node3D] = []
var _meshes: TerrainMeshes = TerrainMeshes.new()
## Por vehículo: loma que pisó y todavía no terminó de dejar (-1 ninguna), y si voló.
var _mound: PackedInt32Array = PackedInt32Array()
var _flew: Array[bool] = []


func setup(source: RaceSource, vehicles: RaceVehicles, effects: Effects,
		audio: AudioDirector) -> void:
	_source = source
	_vehicles = vehicles
	_effects = effects
	_audio = audio


func _ready() -> void:
	_noise.frequency = 0.55
	var looks: Dictionary = Looks.of(_source.track.environment)
	for piece: TerrainPiece in _source.track.terrain:
		var seed_value: int = absi(hash([piece.position, piece.yaw_step]))
		var names: Array = looks[piece.kind]
		var id: StringName = names[seed_value % names.size()]
		var tones: Array = STYLES.get(id, {}).get("color", [Color.WHITE])
		_styles.append(id)
		_colors.append(tones[(seed_value >> 4) % tones.size()])
		var node: Node3D = null
		match piece.kind:
			TerrainPiece.Kind.PUDDLE, TerrainPiece.Kind.MUD:
				node = _sheet(piece, id, _colors[-1])
			TerrainPiece.Kind.MOUND:
				var choice: int = seed_value >> 8
				node = _meshes.mound(piece, id, choice)
				_colors[-1] = _meshes.mound_material(id, choice).get_shader_parameter(&"base")
			TerrainPiece.Kind.CARDBOARD:
				node = _meshes.cardboard(piece)
		if node != null:
			node.position = piece.position
			add_child(node)
	var count: int = _source.state.vehicles.size()
	_inside.resize(count)
	_inside.fill(-1)
	_wait.resize(count)
	_mound.resize(count)
	_mound.fill(-1)
	_flew.resize(count)
	_dirt.resize(count)
	for index: int in count:
		var overlay := ShaderMaterial.new()
		overlay.shader = DirtShader
		_overlays.append(overlay)
		_worn.append(false)


func update(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	if _warmup >= 0:
		_warm_up(camera)
	if _styles.is_empty():
		return
	var views: Array[Node3D] = _vehicles.views()
	for vehicle: VehicleState in _source.state.vehicles:
		var view := views[vehicle.id] as VehicleView
		var piece: int = _piece_under(vehicle)
		var entered: bool = piece >= 0 and _inside[vehicle.id] != piece
		_inside[vehicle.id] = piece
		if vehicle.respawn_ticks > 0 or vehicle.is_eliminated():
			_dirt[vehicle.id] = 0.0
		else:
			_dirt[vehicle.id] = maxf(0.0, _dirt[vehicle.id] - delta)
		var near: bool = view.visible \
				and camera.global_position.distance_to(view.global_position) < REACH
		if vehicle.category == VehicleState.Category.GROUND:
			_dust(vehicle, piece, near)
		if piece >= 0 and near:
			match _source.track.terrain[piece].kind:
				TerrainPiece.Kind.PUDDLE, TerrainPiece.Kind.MUD:
					_splash(vehicle, view, piece, entered, delta, camera)
				TerrainPiece.Kind.CARDBOARD:
					if entered and vehicle.category == VehicleState.Category.GROUND:
						_sound("scrape", vehicle, view, camera)
		_wear(vehicle.id, view)


# Pieza bajo el vehículo: apoyado (autos) o pasando bajo (naves). -1 si ninguna.
func _piece_under(vehicle: VehicleState) -> int:
	var ship: bool = vehicle.category == VehicleState.Category.SPACE
	if vehicle.category == VehicleState.Category.AIR or not vehicle.is_active() \
			or (not ship and not vehicle.grounded):
		return -1
	var track: TrackDefinition = _source.track
	for index: int in track.terrain_grid().collect(vehicle.position, 6.0, PackedInt32Array()):
		var piece: TerrainPiece = track.terrain[index]
		var above: float = vehicle.position.y - piece.position.y
		if above > 0.0 and above < (WASH_HEIGHT if ship else 3.0) \
				and piece.covers(vehicle.position):
			return index
	return -1


func _splash(vehicle: VehicleState, view: VehicleView, index: int, entered: bool, delta: float,
		camera: Camera3D) -> void:
	var piece: TerrainPiece = _source.track.terrain[index]
	var ship: bool = vehicle.category == VehicleState.Category.SPACE
	var speed: float = vehicle.linear_velocity.length()
	var mud: bool = piece.kind == TerrainPiece.Kind.MUD
	if not ship and mud:
		_dirt[vehicle.id] = DIRT_SECONDS
		_overlays[vehicle.id].set_shader_parameter(&"base", _colors[index])
	if speed < (WASH_SPEED if ship else SPLASH_SPEED):
		return
	_wait[vehicle.id] += delta * SPLASH_RATE
	if not entered and _wait[vehicle.id] < 1.0:
		return
	_wait[vehicle.id] = 0.0
	var color: Color = _colors[index] if mud else STYLES[_styles[index]]["spray"]
	var power: float = clampf(speed / 60.0, 0.3, 1.2) * (1.4 if entered else 0.8)
	var floor_y: float = piece.position.y
	for side: float in [-1.0, 1.0]:
		var at: Vector3 = view.global_position + view.global_basis.x * side * 0.8 \
				+ view.global_basis.z * (-0.6 if entered else 1.0)
		at.y = floor_y + 0.2
		_effects.splash(at, vehicle.linear_velocity, color, power, floor_y, mud)
	if entered and not ship:
		_sound("squelch" if mud else "splash", vehicle, view, camera)


func _sound(sound: String, vehicle: VehicleState, view: VehicleView, camera: Camera3D) -> void:
	if _audio == null:
		return
	var far: float = camera.global_position.distance_to(view.global_position)
	if vehicle.id == _source.player_id or far < SOUND_REACH:
		_audio.play(sound, AudioDirector.EFFECTS,
				-4.0 if vehicle.id == _source.player_id else -10.0 - far * 0.3)


# Tierra o pelusa al despegar de una loma y al volver a apoyar.
func _dust(vehicle: VehicleState, piece: int, near: bool) -> void:
	var id: int = vehicle.id
	var track: TrackDefinition = _source.track
	if piece >= 0 and track.terrain[piece].kind == TerrainPiece.Kind.MOUND:
		_mound[id] = piece
		return
	var from: int = _mound[id]
	if from < 0 or from >= track.terrain.size():
		return
	var flying: bool = not vehicle.grounded
	var floor_y: float = track.terrain[from].position.y
	if flying == _flew[id]:
		if not flying:
			_mound[id] = -1
		return
	_flew[id] = flying
	if near:
		var at: Vector3 = vehicle.position
		at.y = floor_y + 0.3
		_effects.splash(at, vehicle.linear_velocity * 0.6, _colors[from], 0.8, floor_y, true)
		if not flying:
			_effects.landing(at, floor_y)
	if not flying:
		_mound[id] = -1


# Pone o quita la capa de barro y la desvanece.
func _wear(id: int, view: VehicleView) -> void:
	var dirty: bool = _dirt[id] > 0.0
	if dirty:
		var overlay: ShaderMaterial = _overlays[id]
		overlay.set_shader_parameter(&"amount", minf(1.0, _dirt[id] / (DIRT_SECONDS * 0.5)))
		overlay.set_shader_parameter(&"center", view.global_position)
		overlay.set_shader_parameter(&"up", view.global_basis.y.normalized())
	if dirty == _worn[id]:
		return
	_worn[id] = dirty
	for part: GeometryInstance3D in view.dirtiable():
		part.material_overlay = _overlays[id] if dirty else null


func _material(id: StringName, color: Color) -> ShaderMaterial:
	var key: String = "%s %s" % [id, color]
	if _materials.has(key):
		return _materials[key]
	var style: Dictionary = STYLES[id]
	var material := ShaderMaterial.new()
	material.render_priority = WATER_PRIORITY if style.has("water") else PRIORITY
	if style.has("water"):
		material.shader = PuddleShader
		material.set_shader_parameter(&"film", color)
		material.set_shader_parameter(&"body", style["body"])
		material.set_shader_parameter(&"shine", 1.0 if id == &"water" else 0.35)
		# Reflejo más azul que el de los charcos fijos: se reconoce de lejos (RF-81).
		if id == &"water":
			material.set_shader_parameter(&"sky_low", Color(0.68, 0.78, 0.9))
			material.set_shader_parameter(&"sky_high", Color(0.3, 0.52, 0.88))
	else:
		material.shader = MudShader
		material.set_shader_parameter(&"base", color)
		material.set_shader_parameter(&"wet", style["wet"])
		material.set_shader_parameter(&"dry", style["dry"])
		material.set_shader_parameter(&"opacity", style.get("opacity", 1.0))
	_materials[key] = material
	return material


func _sheet(piece: TerrainPiece, id: StringName, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _puddle_mesh(piece) if STYLES[id].has("water") \
			else _mud_mesh(piece, STYLES[id]["height"])
	node.material_override = _material(id, color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node


# El alfa separa la lámina de agua de la franja mojada, como en puddle.gdshader.
func _puddle_mesh(piece: TerrainPiece) -> ArrayMesh:
	var rings: Array[Vector3] = [Vector3(0.6, 0.0, 0.8), Vector3(0.88, 0.0, 0.72),
			Vector3(1.0, 0.0, 0.5), Vector3(1.0, RIM * 0.5, 0.32), Vector3(1.0, RIM, 0.0)]
	return _disc(piece, rings, 0.8, PUDDLE_HEIGHT, 0.0)


func _mud_mesh(piece: TerrainPiece, relief: float) -> ArrayMesh:
	var rings: Array[Vector3] = [Vector3(0.2, 0.0, 1.0), Vector3(0.4, 0.0, 1.0),
			Vector3(0.55, 0.0, 1.0), Vector3(0.7, 0.0, 1.0), Vector3(0.82, 0.0, 0.95),
			Vector3(0.92, 0.0, 0.8), Vector3(1.0, 0.0, 0.55), Vector3(1.0, RIM, 0.1)]
	return _disc(piece, rings, 1.0, MUD_HEIGHT, relief)


# Disco irregular. Cada anillo: fracción del borde, extra hacia afuera y alfa.
func _disc(piece: TerrainPiece, rings: Array[Vector3], center_alpha: float, lift: float,
		relief: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color(1, 1, 1, center_alpha))
	tool.add_vertex(Vector3(0.0, lift + _bump(piece, Vector2.ZERO, 0.0, relief), 0.0))
	for ring: Vector3 in rings:
		for index: int in SEGMENTS:
			var angle: float = TAU * index / SEGMENTS
			var flat := Vector2(cos(angle), sin(angle)) * (piece.edge(angle) * ring.x + ring.y)
			tool.set_color(Color(1, 1, 1, ring.z))
			tool.add_vertex(Vector3(flat.x, lift + _bump(piece, flat,
					1.0 if ring.y > 0.0 else ring.x, relief), flat.y))
	for index: int in SEGMENTS:
		var next: int = (index + 1) % SEGMENTS
		# Sentido horario visto desde arriba: la cara mira hacia arriba.
		tool.add_index(0)
		tool.add_index(1 + index)
		tool.add_index(1 + next)
		for ring: int in rings.size() - 1:
			var inner: int = 1 + ring * SEGMENTS
			var outer: int = inner + SEGMENTS
			for corner: int in [inner + index, outer + index, outer + next, inner + index,
					outer + next, inner + next]:
				tool.add_index(corner)
	tool.generate_normals()
	return tool.commit()


# Altura del relieve: montículos que se aplanan hacia el borde. Visual, sin colisión.
func _bump(piece: TerrainPiece, flat: Vector2, along: float, relief: float) -> float:
	var grain: float = _noise.get_noise_2d(piece.position.x + flat.x * 2.0,
			piece.position.z + flat.y * 2.0) * 0.5 + 0.5
	return relief * grain * (1.0 - along * along)


# Dibuja cada sombreador una vez frente a la cámara: se compilan en la carga y no al pisar.
func _warm_up(camera: Camera3D) -> void:
	_warmup -= 1
	if _warmers.is_empty():
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.01
		var dirt := ShaderMaterial.new()
		dirt.shader = DirtShader
		var card: TerrainPiece = TerrainPiece.create(TerrainPiece.Kind.CARDBOARD,
				Vector3.ZERO, 0, 3.0)
		for material: ShaderMaterial in [_material(&"water", Color.BLACK),
				_material(&"mud", Color.BLACK), dirt, _meshes.mound_material(&"earth", 0),
				_meshes.cardboard_material(card)]:
			var node := MeshInstance3D.new()
			node.mesh = quad
			node.material_override = material
			add_child(node)
			_warmers.append(node)
	for node: Node3D in _warmers:
		node.global_position = camera.global_position - camera.global_basis.z * 2.0
	if _warmup < 0:
		for node: Node3D in _warmers:
			node.queue_free()
		_warmers.clear()
