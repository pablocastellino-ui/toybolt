extends "res://tests/base_test.gd"
## Terreno sorpresa: sorteo, red, lugares permitidos, colisiones y efecto sobre los autos.

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TerrainLayout: GDScript = preload("res://content/tracks/terrain_layout.gd")
const Looks: GDScript = preload("res://content/tracks/terrain_looks.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const RaceHelper: GDScript = preload("res://tests/race_helper.gd")
const Harness: GDScript = preload("res://tests/net_harness.gd")

const SEEDS: Array[int] = [1, 7, 4242]
## Tope por sorteo; el objetivo es 30 ms y se deja margen para máquinas cargadas.
const BUDGET_MSEC: float = 60.0

var _node: TrackBuilder
var _fixture: Fixture
var _net: Harness
var _last: RaceSimulation


func after_each() -> void:
	if _node != null:
		_node.free()
		_node = null
	if _fixture != null:
		_fixture.dispose()
		_fixture = null
	if _net != null:
		_net.dispose()
		_net = null


func _load(id: String) -> void:
	if _node != null:
		_node.free()
	_node = TrackRegistry.scene(id).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_node)
	_node.build()
	_node.definition.prepare()


func _config(race_seed: int, category: VehicleState.Category = VehicleState.Category.GROUND,
		battle: bool = false) -> RaceConfig:
	var config: RaceConfig = RaceSetup.create(4, category, true)
	config.race_seed = race_seed
	if battle:
		config.use_battle()
	return config


func _same(a: Array[TerrainPiece], b: Array[TerrainPiece]) -> bool:
	if a.size() != b.size():
		return false
	for index: int in a.size():
		if not a[index].equals(b[index]):
			return false
	return true


func test_same_seed_gives_the_same_list() -> void:
	for id: String in ["park", "kitchen", "backyard_arena"]:
		_load(id)
		var first: Array[TerrainPiece] = _node.place_terrain(_config(5))
		assert_true(not first.is_empty(), "%s: sin piezas" % id)
		assert_true(_same(first, _node.place_terrain(_config(5))), "%s: cambió" % id)
		assert_true(not _same(first, _node.place_terrain(_config(6))), "%s: otra semilla" % id)


func test_race_info_round_trip_and_damaged_data() -> void:
	_load("park")
	var pieces: Array[TerrainPiece] = _node.place_terrain(_config(3))
	var info: Dictionary = {"race": 1, "track": "park", "category": 0, "laps": 3,
			"countdown_ticks": 180, "max_ticks": 36000, "finish_countdown_ticks": 1800,
			"participants": [{"archetype": 0, "color": 0, "player": true}], "terrain": pieces}
	var data: PackedByteArray = NetMessages.race_start(info)
	var decoded: Dictionary = NetMessages.decode_race_start(data)
	assert_true(_same(decoded.get("terrain", [] as Array[TerrainPiece]), pieces), "ida y vuelta")
	# Cada pieza ocupa 10 bytes: tipo, x, y, z, giro, radio y detalle.
	var count_at: int = data.size() - pieces.size() * 10 - 1
	var first: int = count_at + 1
	for damage: Array in [[count_at, 200], [count_at, pieces.size() + 1],
			[count_at, pieces.size() - 1], [first, TerrainPiece.RADII.size()], [first + 8, 0],
			[first + 8, 255]]:
		var broken: PackedByteArray = data.duplicate()
		broken[damage[0]] = damage[1]
		assert_true(NetMessages.decode_race_start(broken).is_empty(), "aceptó %s" % [damage])
	assert_true(NetMessages.decode_race_start(data.slice(0, data.size() - 1)).is_empty(),
			"cortado")


func test_track_pieces_respect_the_limits() -> void:
	var ids: Array[String] = shard(TrackRegistry.ids())
	var worst: float = 0.0
	for id: String in ids:
		_load(id)
		var track: TrackDefinition = _node.definition
		for race_seed: int in SEEDS:
			var started: int = Time.get_ticks_usec()
			var pieces: Array[TerrainPiece] = _node.place_terrain(_config(race_seed))
			worst = maxf(worst, (Time.get_ticks_usec() - started) / 1000.0)
			var label: String = "%s, semilla %d" % [id, race_seed]
			# La pista de prueba es corta y con muros: alcanza con menos.
			var least: int = 1 if id == TrackRegistry.TEST else TerrainLayout.RACE_COUNT.x
			assert_true(pieces.size() >= least and pieces.size() <= TerrainLayout.RACE_COUNT.y,
					"%s: %d piezas" % [label, pieces.size()])
			if id != TrackRegistry.TEST:
				_check_share(pieces, track.environment, label)
			var offsets: Array[float] = []
			for piece: TerrainPiece in pieces:
				var offset: float = _offset_of(track, piece.position)
				var lateral: float = (piece.position - track.point_at(offset)) \
						.dot(track.side_at(offset))
				assert_true(absf(lateral) + _across(piece) <= track.half_width + 0.3,
						"%s: fuera de la calzada" % label)
				assert_true(maxf(track.half_width - lateral, track.half_width + lateral)
						- _across(piece) >= TerrainLayout.FREE_LANE - 0.3, "%s: sin carril" % label)
				assert_true(offset > TerrainLayout.AFTER_START - 1.0
						and offset < track.length() - TerrainLayout.BEFORE_START + 1.0,
						"%s: en la largada (%.0f)" % [label, offset])
				assert_true(track.bend_at(offset) <= TerrainLayout.MAX_BEND + 0.05,
						"%s: en curva" % label)
				assert_true(not _node.is_elevated(offset), "%s: en un puente" % label)
				for ramp: Dictionary in _node.ramps():
					var past: float = track.offset_delta(track.closest_offset(ramp["at"]), offset)
					assert_true(past < -20.0 or past > TrackBuilder.ramp_span(ramp) + 20.0,
							"%s: en un salto" % label)
				for other: float in offsets:
					assert_true(absf(track.offset_delta(other, offset))
							>= TerrainLayout.ROAD_SPACING - 2.0, "%s: juntas" % label)
				offsets.append(offset)
				_check_clear(track, piece, label)
	assert_true(worst < BUDGET_MSEC, "sorteo de %.1f ms" % worst)
	print("  terreno en pistas: peor sorteo %.1f ms" % worst)


func test_arena_pieces_respect_the_limits() -> void:
	var worst: float = 0.0
	for id: String in shard(TrackRegistry.arenas()):
		_load(id)
		var track: TrackDefinition = _node.definition
		for race_seed: int in SEEDS:
			var started: int = Time.get_ticks_usec()
			var pieces: Array[TerrainPiece] = _node.place_terrain(
					_config(race_seed, VehicleState.Category.GROUND, true))
			worst = maxf(worst, (Time.get_ticks_usec() - started) / 1000.0)
			var label: String = "%s, semilla %d" % [id, race_seed]
			assert_true(pieces.size() >= TerrainLayout.BATTLE_COUNT.x
					and pieces.size() <= TerrainLayout.BATTLE_COUNT.y,
					"%s: %d piezas" % [label, pieces.size()])
			_check_share(pieces, track.environment, label)
			for index: int in pieces.size():
				var piece: TerrainPiece = pieces[index]
				for spawn: Transform3D in track.spawns:
					assert_true(_flat(spawn.origin, piece.position)
							>= TerrainLayout.SPAWN_CLEARANCE + piece.reach() - 0.1,
							"%s: junto a una salida" % label)
				for other: TerrainPiece in pieces.slice(index + 1):
					assert_true(_flat(other.position, piece.position)
							> other.reach() + piece.reach(), "%s: encimadas" % label)
				_check_clear(track, piece, label)
	assert_true(worst < BUDGET_MSEC, "sorteo de %.1f ms" % worst)
	print("  terreno en arenas: peor sorteo %.1f ms" % worst)


# Piso de la pieza a la vista desde arriba en todo su contorno y sin otros sueltos encima.
func _check_clear(track: TrackDefinition, piece: TerrainPiece, label: String) -> void:
	var world: SimWorld = _node.create_world()
	var outline: PackedVector3Array = piece.outline()
	var loose: bool = piece.kind >= TerrainPiece.Kind.LITTER
	for index: int in outline.size():
		if loose:
			break
		# Entre dos vértices: justo sobre una arista el rayo puede colarse.
		var inside: Vector3 = piece.position.lerp(
				outline[index].lerp(outline[(index + 1) % outline.size()], 0.5), 0.9)
		var hit: SimHit = world.raycast(inside + Vector3.UP * 2.0, inside + Vector3.DOWN)
		assert_true(hit.hit and hit.surface != null and hit.surface.overlay
				and hit.position.y - piece.position.y > 0.01
				and hit.position.y - piece.position.y < 1.15 and hit.normal.y > 0.8,
				"%s: sin superficie de tipo %d en %s" % [label, piece.kind, inside.round()])
	var own: int = TerrainLayout.loose(track.terrain, track.environment).size()
	for spot: MovableSpot in track.movables.slice(0, track.movables.size() - own):
		assert_true(absf(spot.position.y - piece.position.y) > 6.0
				or _flat(spot.position, piece.position) > piece.radius,
				"%s: sobre un suelto" % label)


# Cuánto ocupa a cada lado sobre la calzada: el cartón va a lo largo.
func _across(piece: TerrainPiece) -> float:
	return piece.half_width() if piece.kind == TerrainPiece.Kind.CARDBOARD else piece.radius


func _offset_of(track: TrackDefinition, point: Vector3) -> float:
	return track.closest_offset(point)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_replacing_leaves_nothing_behind() -> void:
	_load("backyard_arena")
	var world: SimWorld = _node.create_world()
	var bodies: int = _node.find_children("*", "StaticBody3D", true, false).size()
	var movables: Array[MovableSpot] = _node.definition.movables.duplicate()
	var first: Array[TerrainPiece] = _node.place_terrain(
			_config(1, VehicleState.Category.GROUND, true))
	var second: Array[TerrainPiece] = _node.place_terrain(
			_config(2, VehicleState.Category.GROUND, true))
	assert_equal(_node.find_children("*", "StaticBody3D", true, false).size(),
			bodies + _solid(second), "cuerpos")
	var loose: int = TerrainLayout.loose(second, _node.definition.environment).size()
	assert_true(loose > 0, "sin sueltos")
	assert_equal(_node.definition.movables.size(), movables.size() + loose, "sueltos")
	assert_equal(_node.definition.movable_grid().count(), movables.size() + loose, "índice")
	assert_equal(_node.definition.terrain.size(), second.size(), "lista")
	for piece: TerrainPiece in first:
		if second.any(func(other: TerrainPiece) -> bool: return _flat(other.position,
				piece.position) < 12.0):
			continue
		var hit: SimHit = world.raycast(piece.position + Vector3.UP * 2.0, piece.position
				+ Vector3.DOWN)
		assert_true(hit.hit and (hit.surface == null or not hit.surface.overlay),
				"quedó la lámina anterior")
	_node.set_terrain([], true)
	assert_equal(_node.find_children("*", "StaticBody3D", true, false).size(), bodies,
			"sin restos")
	assert_true(_node.definition.movables == movables, "la lista no volvió a la original")
	assert_equal(_node.definition.movable_grid().count(), movables.size(), "índice viejo")


func _solid(pieces: Array[TerrainPiece]) -> int:
	return pieces.filter(func(piece: TerrainPiece) -> bool:
		return piece.kind < TerrainPiece.Kind.LITTER).size()


func test_flyers_see_it_without_collision() -> void:
	_load("park")
	var bodies: int = _node.find_children("*", "StaticBody3D", true, false).size()
	for category: VehicleState.Category in [VehicleState.Category.AIR,
			VehicleState.Category.SPACE]:
		var pieces: Array[TerrainPiece] = _node.place_terrain(_config(1, category))
		assert_true(not pieces.is_empty() and _node.definition.terrain.size() == pieces.size(),
				"se ve")
		assert_equal(_node.find_children("*", "StaticBody3D", true, false).size(), bodies,
				"sin colisión")


func test_disabled_terrain_puts_nothing() -> void:
	_load("park")
	_node.place_terrain(_config(1))
	var config: RaceConfig = _config(1)
	config.terrain = false
	assert_true(_node.place_terrain(config).is_empty(), "lista")
	assert_true(_node.definition.terrain.is_empty(), "pista limpia")


# Un auto lanzado en +lateral sobre una pieza (o sobre nada, con kind < 0).
func _drive(kind: int, sideways: float, turbo: bool, ticks: int) -> Dictionary:
	if _fixture != null:
		_fixture.dispose()
	_fixture = Fixture.create_flat()
	var piece: TerrainPiece = null
	if kind >= 0:
		piece = TerrainPiece.create(kind as TerrainPiece.Kind, Vector3(0, 0, -100), 40, 6.0)
		_fixture.root.add_child(TerrainLayout.create_bodies([piece] as Array[TerrainPiece]))
	var simulation: RaceSimulation = RaceHelper.create(_fixture)
	var vehicle: VehicleState = RaceHelper.place(simulation, 0, 70.0)
	var stats: VehicleStats = simulation.config.participants[0].stats
	var top: float = simulation.config.ground_tuning.max_speed_for(stats)
	vehicle.linear_velocity = Vector3(sideways, 0.0, -top * (1.5 if turbo else 1.0))
	vehicle.turbo_ticks = 600 if turbo else 0
	var input := VehicleInput.new()
	input.throttle = 1.0
	var result: Dictionary = {"rise": 0.0, "tilt": 0.0, "speed": INF, "drift": 0.0,
			"vertical": 0.0, "inside": 0}
	var rest: float = vehicle.position.y
	for index: int in ticks:
		RaceHelper.run(simulation, 1, {0: input})
		result["rise"] = maxf(result["rise"], absf(vehicle.position.y - rest))
		result["vertical"] = maxf(result["vertical"], absf(vehicle.linear_velocity.y))
		result["tilt"] = maxf(result["tilt"],
				(Basis(vehicle.rotation).y).angle_to(Vector3.UP))
		result["speed"] = minf(result["speed"], -vehicle.linear_velocity.z)
		if piece != null and piece.covers(vehicle.position):
			result["inside"] += 1
	result["drift"] = vehicle.position.x
	return result


func test_puddle_slides_and_mud_slows() -> void:
	var dry: Dictionary = _drive(-1, 12.0, false, 20)
	var puddle: Dictionary = _drive(TerrainPiece.Kind.PUDDLE, 0.0, false, 40)
	var mud: Dictionary = _drive(TerrainPiece.Kind.MUD, 0.0, false, 40)
	assert_true(puddle["inside"] > 3 and mud["inside"] > 3, "no la pisó")
	assert_true(mud["speed"] < puddle["speed"] - 3.0, "barro %.1f, charco %.1f"
			% [mud["speed"], puddle["speed"]])
	assert_true(dry["speed"] > mud["speed"] + 8.0, "seco %.1f" % dry["speed"])
	# Patina: un empujón de costado sobre el charco corre más el auto.
	var slide: float = _slide(true)
	var grip: float = _slide(false)
	assert_true(slide > grip * 1.3, "charco %.2f, seco %.2f" % [slide, grip])


# Cuánto se corre de costado un auto parado de costado sobre charco o piso seco.
func _slide(wet: bool) -> float:
	if _fixture != null:
		_fixture.dispose()
	_fixture = Fixture.create_flat()
	if wet:
		_fixture.root.add_child(TerrainLayout.create_bodies([TerrainPiece.create(
				TerrainPiece.Kind.PUDDLE, Vector3(0, 0, -100), 0, 6.0)] as Array[TerrainPiece]))
	var simulation: RaceSimulation = RaceHelper.create(_fixture)
	var vehicle: VehicleState = RaceHelper.place(simulation, 0, 100.0)
	vehicle.linear_velocity = Vector3(14.0, 0.0, 0.0)
	RaceHelper.run(simulation, 20)
	return vehicle.position.x


func test_crossing_the_edge_at_full_speed_does_not_lift() -> void:
	for kind: int in [TerrainPiece.Kind.PUDDLE, TerrainPiece.Kind.MUD,
			TerrainPiece.Kind.CARDBOARD]:
		for turbo: bool in [false, true]:
			var result: Dictionary = _drive(kind, 0.0, turbo, 45)
			var label: String = "tipo %d, turbo %s" % [kind, turbo]
			assert_true(result["inside"] > 0, "%s: no la pisó" % label)
			assert_true(result["rise"] < 0.05, "%s: subió %.3f" % [label, result["rise"]])
			assert_true(result["vertical"] < 1.0, "%s: sacudón %.2f"
					% [label, result["vertical"]])
			assert_true(result["tilt"] < 0.02, "%s: inclinó %.3f" % [label, result["tilt"]])


func test_online_race_shares_the_list() -> void:
	_load("park")
	_net = Harness.new(2)
	_net.server = NetServer.new(_net.hub.server, _node.create_world(), _node.definition)
	_net.server.builder = _node
	_net.server.track_id = "park"
	_net.server.participants = 2
	_net.server.countdown_ticks = 30
	_net.server.race_seed = 11
	var first: Harness.Player = _net.join()
	_net.run(3)
	first.client.set_ready(true)
	_net.run(10)
	var received: Array[TerrainPiece] = first.client.race_info.get("terrain",
			[] as Array[TerrainPiece])
	assert_true(not received.is_empty() and _same(received, _node.definition.terrain),
			"lista distinta: %d y %d" % [received.size(), _node.definition.terrain.size()])


func _check_share(pieces: Array[TerrainPiece], environment: String, label: String) -> void:
	for kind: int in Looks.of(environment):
		var count: int = pieces.filter(func(piece: TerrainPiece) -> bool:
			return piece.kind == kind).size()
		assert_true(count > 0, "%s: falta el tipo %d" % [label, kind])
		assert_true(count <= pieces.size() * TerrainLayout.MAX_SHARE,
				"%s: %d de %d del tipo %d" % [label, count, pieces.size(), kind])


# Carrera sobre suelo plano con una pieza en (0, 0, -100), con sus colisiones y sueltos.
func _lay(piece: TerrainPiece) -> RaceSimulation:
	if _fixture != null:
		_fixture.dispose()
	_fixture = Fixture.create_flat()
	var pieces: Array[TerrainPiece] = [piece]
	_fixture.root.add_child(TerrainLayout.create_bodies(pieces))
	_fixture.track.set_terrain(pieces, TerrainLayout.loose(pieces, "park"))
	return RaceHelper.create(_fixture)


# Todas las formas: cada tipo en sus tamaños extremos; el cartón, plano y levantado.
func _shapes() -> Array[TerrainPiece]:
	var result: Array[TerrainPiece] = []
	for kind: int in TerrainPiece.Kind.values():
		var details: Array[int] = [0, 16]
		if kind == TerrainPiece.Kind.CARDBOARD:
			details = [0, 16, 1, 17]
		for detail: int in details:
			var radii: Vector2 = TerrainPiece.RADII[kind]
			result.append(TerrainPiece.create(kind as TerrainPiece.Kind, Vector3(0, 0, -100),
					64, radii.x if detail < 2 else radii.y, detail))
	return result


# Cruza la pieza desde el ángulo dado. Devuelve cuánto subió, el vuelo más largo en planta,
# cuánto se inclinó, hasta dónde llegó y la velocidad mínima.
func _cross(piece: TerrainPiece, angle: float, speed: float, lateral: float = 0.0) -> Dictionary:
	var simulation: RaceSimulation = _lay(piece)
	_last = simulation
	var vehicle: VehicleState = RaceHelper.place(simulation, 0, 100.0)
	var from := Vector3(cos(angle), 0.0, sin(angle))
	var side: Vector3 = from.cross(Vector3.UP)
	var forward: Vector3 = -from
	var stats: VehicleStats = simulation.config.participants[0].stats
	var rest: float = vehicle.position.y
	vehicle.position = piece.position + from * 20.0 + side * lateral + Vector3.UP * rest
	vehicle.rotation = VehicleMotion.rotation_from(forward, Vector3.UP)
	vehicle.linear_velocity = forward * speed
	var top: float = simulation.config.ground_tuning.max_speed_for(stats)
	vehicle.turbo_ticks = 600 if speed > top + 1.0 else 0
	var input := VehicleInput.new()
	input.throttle = clampf(speed / top, 0.25, 1.0)
	var result: Dictionary = {"rise": 0.0, "jump": 0.0, "tilt": 0.0, "past": -20.0,
			"speed": INF, "respawn": false}
	var took_off: Vector3 = Vector3.ZERO
	var airborne: bool = false
	for index: int in 90:
		RaceHelper.run(simulation, 1, {0: input})
		var away: float = (vehicle.position - piece.position).dot(forward)
		result["past"] = maxf(result["past"], away)
		result["rise"] = maxf(result["rise"], vehicle.position.y - rest)
		result["tilt"] = maxf(result["tilt"], Basis(vehicle.rotation).y.angle_to(Vector3.UP))
		if away < 12.0:
			result["speed"] = minf(result["speed"], vehicle.linear_velocity.dot(forward))
		result["respawn"] = result["respawn"] or vehicle.respawn_ticks > 0
		if not vehicle.grounded and not airborne:
			took_off = vehicle.position
		if not vehicle.grounded:
			result["jump"] = maxf(result["jump"], _flat(took_off, vehicle.position))
		airborne = not vehicle.grounded
		if result["past"] > 15.0 and vehicle.grounded:
			break
	return result


func test_no_piece_launches_flips_or_stops_a_car() -> void:
	var worst: Dictionary = {}
	for piece: TerrainPiece in _shapes():
		for speed: float in [20.0, 60.0, 90.0, 135.0]:
			for direction: int in 16:
				var result: Dictionary = _cross(piece, TAU * direction / 16.0, speed)
				var label: String = "tipo %d/%d r%.1f, %.0f u/s, rumbo %d" % [piece.kind,
						piece.variant, piece.radius, speed, direction]
				assert_true(result["past"] > 8.0, "%s: se quedó en %.1f"
						% [label, result["past"]])
				assert_true(result["rise"] <= 4.0, "%s: subió %.1f" % [label, result["rise"]])
				assert_true(result["jump"] <= 25.0, "%s: saltó %.1f" % [label, result["jump"]])
				assert_true(result["tilt"] < 0.8, "%s: inclinó %.2f" % [label, result["tilt"]])
				assert_true(not result["respawn"], "%s: reapareció" % label)
				assert_true(result["speed"] > speed * 0.5,
						"%s: frenó a %.0f" % [label, result["speed"]])
				var seen: Dictionary = worst.get_or_add(piece.kind,
						{"rise": 0.0, "jump": 0.0, "tilt": 0.0, "kept": 1.0})
				for key: String in ["rise", "jump", "tilt"]:
					seen[key] = maxf(seen[key], result[key])
				seen["kept"] = minf(seen["kept"], result["speed"] / speed)
	for kind: int in worst:
		print("  tipo %d: %s" % [kind, worst[kind]])


func test_litter_and_boxes_barely_slow_and_fly_away() -> void:
	for kind: TerrainPiece.Kind in [TerrainPiece.Kind.LITTER, TerrainPiece.Kind.BOX]:
		var limit: float = 0.95 if kind == TerrainPiece.Kind.LITTER else 0.9
		for speed: float in [60.0, 90.0]:
			for lateral: float in [0.0, 0.8]:
				var piece: TerrainPiece = TerrainPiece.create(kind, Vector3(0, 0, -100), 0,
						1.3, 2)
				var result: Dictionary = _cross(piece, PI * 0.5, speed, lateral)
				var flew: int = _last.state.movables.filter(func(movable: MovableState) -> bool:
					return movable.moved).size()
				assert_true(flew > 0, "tipo %d a %.0f: no salió nada volando" % [kind, speed])
				assert_true(result["speed"] >= speed * limit, "tipo %d a %.0f: quedó en %.1f"
						% [kind, speed, result["speed"]])


func test_the_side_of_a_mound_tilts_the_car() -> void:
	var piece: TerrainPiece = TerrainPiece.create(TerrainPiece.Kind.MOUND,
			Vector3(0, 0, -100), 0, 6.0)
	assert_true(_cross(piece, PI * 0.5, 60.0, 4.5)["tilt"] < 0.8, "se dio vuelta")
	var simulation: RaceSimulation = _lay(piece)
	var vehicle: VehicleState = RaceHelper.place(simulation, 0, 80.0, 4.5)
	vehicle.linear_velocity = Vector3(0, 0, -60)
	var input := VehicleInput.new()
	input.throttle = 1.0
	var tilted: bool = false
	for index: int in 40:
		RaceHelper.run(simulation, 1, {0: input})
		tilted = tilted or vehicle.tilt_ticks != 0
	assert_true(tilted, "no quedó en dos ruedas")


func test_shots_cross_mounds_and_mines_rest_on_them() -> void:
	var piece: TerrainPiece = TerrainPiece.create(TerrainPiece.Kind.MOUND,
			Vector3(0, 0, -100), 0, 6.0)
	_lay(piece)
	var from := Vector3(-12, 0.7, -100)
	assert_true(not _fixture.world.sweep_sphere(from, Vector3(24, 0, 0), 0.4,
			SimWorld.SOLID_MASK).hit, "el proyectil choca con la loma")
	var ground: SimHit = _fixture.world.raycast(piece.position + Vector3.UP * 3.0,
			piece.position + Vector3.DOWN)
	assert_true(ground.hit and absf(ground.position.y - piece.mound_height()) < 0.1,
			"el piso no sigue la loma: %.2f" % ground.position.y)


func test_flyers_get_no_litter_nor_boxes() -> void:
	_load("park")
	var movables: int = _node.definition.movables.size()
	for category: VehicleState.Category in [VehicleState.Category.AIR,
			VehicleState.Category.SPACE]:
		for race_seed: int in SEEDS:
			var pieces: Array[TerrainPiece] = _node.place_terrain(_config(race_seed, category))
			assert_true(pieces.all(func(piece: TerrainPiece) -> bool:
				return piece.kind not in Looks.LOOSE_KINDS), "se sortearon sueltos")
			assert_equal(_node.definition.movables.size(), movables, "sueltos")


func test_the_state_packet_fits_with_sixteen_cars() -> void:
	_load("backyard_arena")
	var config: RaceConfig = RaceSetup.create(16, VehicleState.Category.GROUND, true)
	config.race_seed = 7
	config.use_battle()
	_node.place_terrain(config)
	var simulation := RaceSimulation.new(config, _node.create_world(), _node.definition)
	simulation.start()
	for movable: MovableState in simulation.state.movables:
		Movables.wake(movable)
		movable.moved = true
	var inputs: Array[VehicleInput] = []
	for index: int in 16:
		inputs.append(VehicleInput.new())
	var size: int = NetStateCodec.encode(simulation.state, inputs, 1, 0, 0).size()
	assert_true(simulation.state.movables.size() > 60, "pocos sueltos")
	assert_true(size <= NetStateCodec.MAX_STATE_BYTES, "%d bytes" % size)
	print("  estado: %d bytes, %d sueltos" % [size, simulation.state.movables.size()])
