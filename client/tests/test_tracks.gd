extends "res://tests/base_test.gd"
## Validación de las pistas registradas (especificación técnica 5.4).

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")
const Kitchen: GDScript = preload("res://content/tracks/kitchen/kitchen_track.gd")

const CATEGORIES: Array[VehicleState.Category] = [
	VehicleState.Category.GROUND, VehicleState.Category.AIR, VehicleState.Category.SPACE,
]
## Separación entre las muestras de la línea de carrera.
const STEP: float = 1.5

var _node: TrackBuilder
var _track: TrackDefinition
var _world: SimWorld
var _config: RaceConfig


func after_each() -> void:
	_node.free()


func _load(id: String) -> void:
	if _node != null:
		_node.free()
	_node = TrackRegistry.scene(id).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_node)
	_track = _node.build()
	_track.prepare()
	_world = _node.create_world()
	_config = RaceSetup.create(RaceConfig.MAX_PARTICIPANTS, VehicleState.Category.GROUND)


func test_curve_is_closed_and_checkpoints_ordered() -> void:
	for id: String in shard(TrackRegistry.ids()):
		_load(id)
		var curve: Curve3D = _track.curve
		assert_true(curve.get_point_position(0).is_equal_approx(
				curve.get_point_position(curve.point_count - 1)), "%s: curva abierta" % id)
		assert_true(_track.checkpoints.size() >= 3, "%s: faltan puntos de control" % id)
		assert_equal(_track.checkpoints[0], 0.0, "%s: el primero es la meta" % id)
		for index: int in range(1, _track.checkpoints.size()):
			assert_true(_track.checkpoints[index] > _track.checkpoints[index - 1],
					"%s: controles desordenados" % id)
		assert_true(_track.checkpoints[-1] < _track.length(), "%s: control fuera" % id)
		assert_equal(_track.spawns.size(), RaceConfig.MAX_PARTICIPANTS, "%s: salidas" % id)


func test_spawns_and_respawns_are_on_ground_and_free() -> void:
	for id: String in shard(TrackRegistry.ids()):
		_load(id)
		for category: VehicleState.Category in CATEGORIES:
			var tuning: VehicleTuning = _config.tuning_for(category)
			for index: int in RaceConfig.MAX_PARTICIPANTS:
				var point: Vector3 = _track.spawns[index].origin
				_check_place(tuning, point, "%s: salida %d" % [id, index])
				var vehicle := VehicleState.new()
				vehicle.id = index
				vehicle.category = category
				for checkpoint: int in _track.checkpoints.size() + 1:
					vehicle.checkpoints_passed = checkpoint
					vehicle.track_offset = _track.checkpoints[checkpoint % _track.checkpoints.size()]
					_check_respawn(vehicle, tuning, VehicleState.RespawnCause.MANUAL, id)
				# Tras desarmarse reaparece donde estaba: en cualquier punto.
				var offset: float = index * 3.0
				while offset < _track.length():
					vehicle.track_offset = offset
					# Sobre el escalón de la rampa la colisión normal separa al vehículo.
					if not _is_near_ramp(offset):
						_check_respawn(vehicle, tuning, VehicleState.RespawnCause.WRECK, id)
					offset += 25.0


func _check_respawn(vehicle: VehicleState, tuning: VehicleTuning,
		cause: VehicleState.RespawnCause, id: String) -> void:
	Respawn.begin(vehicle, cause, _track)
	var input := VehicleInput.new()
	while vehicle.respawn_ticks > 0:
		Respawn.update(vehicle, input, tuning, _config.participants[vehicle.id].stats, _world,
				_track)
	var where: String = "%s: reaparición de %d en %.0f" % [id, vehicle.id, vehicle.track_offset]
	assert_true(not _world.overlap_sphere(vehicle.position, tuning.collision_radius).hit,
			where + " dentro de geometría")
	if tuning.category == VehicleState.Category.GROUND:
		assert_true(vehicle.grounded, where + " sin suelo")
		var height: float = vehicle.position.y - _track.point_at(vehicle.track_offset).y
		assert_true(absf(height - tuning.ride_height) < 1.0, where + " fuera de la calzada")


func _check_place(tuning: VehicleTuning, point: Vector3, where: String) -> void:
	var center: Vector3 = point
	if tuning.category != VehicleState.Category.GROUND:
		center.y += tuning.spawn_heights[0]
	else:
		var ground: SimHit = _world.raycast(point + Vector3.UP * 3.0, point + Vector3.DOWN * 3.0)
		assert_true(ground.hit and ground.normal.y > VehicleMotion.FLOOR_NORMAL_Y,
				where + " sin suelo")
		center = ground.position + Vector3.UP * tuning.ride_height
	assert_true(not _world.overlap_sphere(center, tuning.collision_radius).hit,
			where + " dentro de geometría")


func test_capsules_are_reachable_and_free() -> void:
	for id: String in shard(TrackRegistry.ids()):
		_load(id)
		assert_true(not _track.capsules.is_empty(), "%s: sin cápsulas" % id)
		for spot: CapsuleSpot in _track.capsules:
			# Sobre o bajo otro tramo, el punto global más cercano puede ser el de ese otro:
			# alcanza con que uno de los que quedan debajo de la cápsula la tenga a mano.
			var reach: float = _track.gate_half_width if spot.off_road else _track.half_width - 1.0
			var reachable: bool = false
			for height: float in [0.0] + TrackBuilder.CAPSULE_HEIGHTS:
				var below: float = _track.closest_offset(spot.position + Vector3.DOWN * height)
				var relative: Vector3 = spot.position - _track.point_at(below)
				var lateral: float = relative.dot(_track.side_at(below))
				reachable = reachable or absf(lateral) < reach and relative.y > 0.5 \
						and relative.y <= _track.corridor_max_height
			# Con un tramo elevado al lado, el más cercano nunca es el propio: se recorre la pista.
			var offset: float = 0.0
			while not reachable and offset < _track.length():
				var apart: Vector3 = spot.position - _track.point_at(offset)
				reachable = apart.y > 0.5 and apart.y <= TrackBuilder.CAPSULE_HEIGHTS[-1] + 0.5 \
						and Vector2(apart.x, apart.z).length() < reach
				offset += STEP
			assert_true(reachable,
					"%s: cápsula inalcanzable en %s" % [id, spot.position])
			assert_true(not _world.overlap_sphere(spot.position, 0.8).hit,
					"%s: cápsula dentro de geometría en %s" % [id, spot.position])


## Al azar, dentro y fuera de la calzada, sin filas ni columnas y sin tramos vacíos.
func test_kitchen_capsules_are_scattered() -> void:
	_load("kitchen")
	for airborne: bool in [false, true]:
		var spots: Array[CapsuleSpot] = _track.capsules.filter(
				func(spot: CapsuleSpot) -> bool: return spot.airborne == airborne)
		var outside: int = 0
		var offsets: Array[float] = []
		for spot: CapsuleSpot in spots:
			outside += int(spot.off_road)
			offsets.append(_track.closest_offset(spot.position))
		var share: float = float(outside) / spots.size()
		assert_true(spots.size() >= 155, "cápsulas: %d" % spots.size())
		assert_true(share > 0.2 and share < 0.5, "afuera: %.2f" % share)
		offsets.sort()
		for index: int in offsets.size() - 1:
			assert_true(offsets[index + 1] - offsets[index] < 230.0,
					"tramo sin cápsulas en %.0f" % offsets[index])
	for first: int in _track.capsules.size():
		for second: int in range(first + 1, _track.capsules.size()):
			var apart: Vector3 = _track.capsules[first].position - _track.capsules[second].position
			assert_true(absf(apart.y) >= 24.0 or Vector2(apart.x, apart.z).length() >= 9.9,
					"cápsulas juntas en %s" % _track.capsules[first].position)


## La línea que sigue PathFollower (la central) no puede tener obstáculos. La rampa es
## parte del suelo: solo cuentan los contactos que no lo sean.
func test_race_lines_are_clear() -> void:
	for id: String in shard(TrackRegistry.ids()):
		_load(id)
		var lines: Array[Vector2] = [Vector2(VehicleState.Category.GROUND,
				_config.ground_tuning.ride_height + 0.3)]
		for category: VehicleState.Category in [VehicleState.Category.AIR,
				VehicleState.Category.SPACE]:
			for level: float in _config.tuning_for(category).spawn_heights:
				lines.append(Vector2(category, level))
		for line: Vector2 in lines:
			var tuning: VehicleTuning = _config.tuning_for(int(line.x) as VehicleState.Category)
			var height: float = line.y
			# A ras del suelo la rampa se sube; más arriba no estorba.
			var low: bool = height < 3.0
			var offset: float = 0.0
			var blocked := PackedStringArray()
			while offset < _track.length():
				# De un obstáculo colgado, como la lámpara de Cocina, se sale por un costado.
				var clear: bool = low and _is_near_ramp(offset)
				for lateral: float in ([0.0] if height < 7.0 else [0.0, 5.5, -5.5]):
					clear = clear or _is_line_clear(offset, lateral, height,
							tuning.collision_radius)
				if not clear:
					blocked.append("%.0f %s" % [offset, _track.point_at(offset)])
				offset += STEP
			assert_true(blocked.is_empty(), "%s: línea %d a %.1f obstruida en %s"
					% [id, int(line.x), height, ", ".join(blocked.slice(0, 4))])


func _is_line_clear(offset: float, lateral: float, height: float, radius: float) -> bool:
	var from: Vector3 = _track.point_at(offset) + _track.side_at(offset) * lateral \
			+ Vector3.UP * height
	var to: Vector3 = _track.point_at(offset + STEP) + _track.side_at(offset + STEP) * lateral \
			+ Vector3.UP * height
	for found: SimHit in [_world.sweep_sphere(from, to - from, radius),
			_world.overlap_sphere(from, radius)]:
		if found.hit and found.normal.y < VehicleMotion.FLOOR_NORMAL_Y:
			return false
	return true


# La rampa es suelo, pero su escalón final queda a la altura de un auto que ya la subió.
func _is_near_ramp(offset: float) -> bool:
	for ramp: Dictionary in _node.ramps():
		var past: float = _track.offset_delta(_track.closest_offset(ramp["at"]), offset)
		if past > -8.0 and past < TrackBuilder.ramp_span(ramp) + 12.0:
			return true
	return false


# Saltos con medidas completas (la rampa de la pista de pruebas no las declara).
func _jumps() -> Array[Dictionary]:
	return _node.ramps().filter(func(ramp: Dictionary) -> bool: return ramp.has("half"))


func _drive(simulation: RaceSimulation) -> Array[RaceEvent]:
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var input: VehicleInput = PathFollower.drive(vehicle,
			simulation.config.tuning_for(vehicle.category),
			simulation.config.participants[0].stats, simulation.track)
	var inputs: Dictionary[int, VehicleInput] = {0: input}
	return simulation.step(inputs)


func _solo(category: VehicleState.Category) -> RaceSimulation:
	var config: RaceConfig = RaceSetup.create(1, category)
	config.countdown_ticks = 0
	config.laps = 2
	var simulation := RaceSimulation.new(config, _world, _track)
	simulation.start()
	return simulation


## Vuelta lanzada de un equilibrado solo: 3 vueltas quedan dentro de RF-07.
func test_kitchen_lap_time() -> void:
	_load("kitchen")
	assert_true(_track.length() >= 4400.0 and _track.length() <= 4700.0,
			"largo %.0f" % _track.length())
	for category: VehicleState.Category in CATEGORIES:
		var simulation: RaceSimulation = _solo(category)
		var laps: Array[int] = []
		while laps.size() < 2 and simulation.state.tick < 14400:
			for event: RaceEvent in _drive(simulation):
				assert_true(event.type != RaceEvent.Type.RESPAWN_STARTED, "reapareció")
				if event.type == RaceEvent.Type.LAP_COMPLETED:
					laps.append(event.tick)
		assert_equal(laps.size(), 2, "vueltas")
		if laps.size() < 2:
			continue
		var seconds: float = (laps[1] - laps[0]) * SimClock.TICK_DELTA
		print("vuelta Cocina %d: %.2f s (%.0f u)" % [category, seconds, _track.length()])
		# La geometría no cambió con las velocidades: los márgenes se dividen por su factor.
		var quicker: float = _config.tuning_for(category).speed_scale
		assert_true(seconds >= 70.0 / quicker and seconds <= 85.0 / quicker,
				"vuelta de %.1f s" % seconds)


## Un equilibrado solo completa una vuelta sin reaparecer, a un ritmo que deja 3 vueltas en
## 3 a 5 minutos de carrera.
func test_themed_lap_time() -> void:
	for id: String in shard(TrackRegistry.playable()):
		if id == "kitchen":
			continue
		_load(id)
		for category: VehicleState.Category in CATEGORIES:
			var simulation: RaceSimulation = _solo(category)
			var lap: int = 0
			while lap == 0 and simulation.state.tick < 7200:
				for event: RaceEvent in _drive(simulation):
					assert_true(event.type != RaceEvent.Type.RESPAWN_STARTED,
							"%s %d: reapareció en %.0f"
							% [id, category, simulation.state.vehicles[0].track_offset])
					if event.type == RaceEvent.Type.LAP_COMPLETED:
						lap = event.tick
			var seconds: float = lap * SimClock.TICK_DELTA
			print("vuelta %s %d: %.2f s (%.0f u)" % [id, category, seconds, _track.length()])
			var quicker: float = _config.tuning_for(category).speed_scale
			assert_true(seconds >= 55.0 / quicker and seconds <= 95.0 / quicker,
					"%s: vuelta de %.1f s" % [id, seconds])


func test_slow_car_gets_past_the_ramps() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		_check_slow_car(id)


func _check_slow_car(id: String) -> void:
	for ramp: Dictionary in _jumps():
		var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		var start: float = _track.closest_offset(ramp["at"])
		# Parado al pie de la rampa: el peor caso.
		VehicleMotion.place(vehicle, _track.point_at(start - 2.0), _track.direction_at(start),
				_config.ground_tuning, simulation.config.participants[0].stats, _world)
		vehicle.track_offset = start - 2.0
		for tick: int in 300:
			_drive(simulation)
		assert_true(vehicle.track_offset > start + TrackBuilder.ramp_span(ramp) + 5.0,
				"%s: trabado en la rampa de %.0f" % [id, start])


## Quien no alcanza a tomar la rampa sigue a su lado en dos ruedas, sin chocar ni subir.
func test_missing_a_ramp_goes_on_two_wheels() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		_check_two_wheels(id)


func _check_two_wheels(id: String) -> void:
	for ramp: Dictionary in _jumps():
		var start: float = _track.closest_offset(ramp["at"])
		var span: float = TrackBuilder.ramp_span(ramp)
		for side: float in [-1.0, 1.0]:
			var edge: float = float(ramp.get("lateral", 0.0)) * side + float(ramp["half"])
			var quicker: float = _config.ground_tuning.speed_scale
			for gap: float in [-0.7, 0.1, 0.4, 0.7]:
				var name: String = "%s: rampa %.0f, lado %+.0f, a %+.1f" % [id, start, side, gap]
				var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
				var vehicle: VehicleState = simulation.state.vehicles[0]
				# Un objeto suelto al costado de la rampa también frenaría.
				simulation.state.movables.clear()
				var forward: Vector3 = _track.direction_at(start)
				VehicleMotion.place(vehicle, _track.point_at(start - 6.0)
						+ _track.side_at(start) * side * (edge + gap), forward,
						_config.ground_tuning, simulation.config.participants[0].stats, _world)
				vehicle.track_offset = start - 6.0
				vehicle.linear_velocity = forward * 60.0 * quicker
				var input := VehicleInput.new()
				input.throttle = 1.0
				var inputs: Dictionary[int, VehicleInput] = {0: input}
				var slowest: float = INF
				var highest: float = 0.0
				var tilted: int = 0
				# Quien la toma necesita unos pasos más para llegar arriba.
				var steps: int = int(span / quicker)
				for tick: int in steps + (8 if gap < -0.5 else 0):
					simulation.step(inputs)
					slowest = minf(slowest, vehicle.linear_velocity.length())
					highest = maxf(highest, vehicle.position.y
							- _track.point_at(vehicle.track_offset).y)
					# La rampa queda del lado contrario al que está el auto.
					tilted += int(vehicle.tilt_ticks * side < 0)
					assert_true(vehicle.tilt_ticks * side <= 0, name + ": lado de la rampa")
				if gap < -0.5:
					assert_equal(tilted, 0, name + ": la toma entera")
					assert_true(highest > float(ramp["height"]), name + ": sube")
					continue
				assert_true(tilted > steps - 14, "%s: %d pasos en dos ruedas" % [name, tilted])
				assert_true(slowest > 57.0 * quicker, "%s: baja a %.0f u/s" % [name, slowest])
				assert_true(highest < 1.9, "%s: sube a %.1f" % [name, highest])


## A velocidad normal y con turbo, el salto cae sobre la calzada.
func test_jumps_land_on_the_road() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		_check_landing(id)


func _check_landing(id: String) -> void:
	for ramp: Dictionary in _jumps():
		var quicker: float = _config.ground_tuning.speed_scale
		for speed: float in [60.0 * quicker, 90.0 * quicker]:
			var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
			var vehicle: VehicleState = simulation.state.vehicles[0]
			var start: float = _track.closest_offset(ramp["at"])
			var forward: Vector3 = _track.direction_at(start)
			var from: Vector3 = _track.point_at(start - 6.0) \
					+ _track.side_at(start) * float(ramp.get("lateral", 0.0))
			VehicleMotion.place(vehicle, from, forward, _config.ground_tuning,
					simulation.config.participants[0].stats, _world)
			vehicle.track_offset = start - 6.0
			vehicle.linear_velocity = forward * speed
			var input := VehicleInput.new()
			input.throttle = 1.0
			var inputs: Dictionary[int, VehicleInput] = {0: input}
			var flew: bool = false
			var landed: float = -1.0
			for tick: int in 90:
				if speed > 60.0 * quicker:
					vehicle.turbo_ticks = 2
				simulation.step(inputs)
				flew = flew or not vehicle.grounded
				if flew and vehicle.grounded and landed < 0.0:
					landed = vehicle.track_offset
					var across: float = (vehicle.position - _track.point_at(landed)) \
							.dot(_track.side_at(landed))
					assert_true(absf(across) < _track.half_width,
							"%s: rampa %.0f a %.0f: cae a %.1f del eje" % [id, start, speed, across])
					print("%s: salto %.0f a %.0f: apoya %.0f u después del labio"
							% [id, start, speed, landed - start - float(ramp["length"])])
			if ramp.has("gap"):
				assert_true(landed > start + float(ramp["length"]) + float(ramp["gap"]),
						"%s: rampa %.0f a %.0f: no pasa el hueco" % [id, start, speed])
			assert_true(landed > 0.0 and vehicle.respawn_ticks == 0,
					"%s: rampa %.0f a %.0f: no aterriza" % [id, start, speed])


## Pegado al objeto del hueco, el auto bajaba tras el labio y chocaba con la recepción.
func test_jumps_do_not_hit_the_far_side() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		_check_far_side(id)


func _check_far_side(id: String) -> void:
	for ramp: Dictionary in _jumps():
		if not ramp.has("gap"):
			continue
		var start: float = _track.closest_offset(ramp["at"])
		var forward: Vector3 = _track.direction_at(start)
		var lip: float = float(ramp["length"])
		var quicker: float = _config.ground_tuning.speed_scale
		for design: float in [55.0, 60.0, 70.0, 90.0]:
			var speed: float = design * quicker
			var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
			var vehicle: VehicleState = simulation.state.vehicles[0]
			VehicleMotion.place(vehicle, _track.point_at(start - 4.0), forward,
					_config.ground_tuning, simulation.config.participants[0].stats, _world)
			vehicle.track_offset = start - 4.0
			var input := VehicleInput.new()
			var hardest: float = 0.0
			for tick: int in 120:
				var along: float = (vehicle.position - _track.point_at(start)).dot(forward)
				if along < lip:
					vehicle.linear_velocity = forward * speed if tick == 0 \
							else vehicle.linear_velocity.normalized() * speed
				var before: float = vehicle.linear_velocity.dot(forward)
				simulation.step({0: input} as Dictionary[int, VehicleInput])
				if along > lip and along < lip + float(ramp["gap"]) + 4.0:
					hardest = maxf(hardest, before - vehicle.linear_velocity.dot(forward))
			assert_true(hardest < 1.5, "%s: %s a %.0f: pierde %.1f u/s de golpe"
					% [id, ramp["model"], speed, hardest])


## Quien cae de un mueble llega al suelo, se destruye ahí y vuelve sano a su último control.
func test_fall_ends_on_the_floor() -> void:
	_load("kitchen")
	for from: Vector3 in [Vector3(-30, 30, 223), Vector3(-90, 30, -80), Vector3(200, 33, 183)]:
		for side: float in [-1.0, 1.0]:
			_check_fall(_track.closest_offset(from), side)
	for id: String in shard(TrackRegistry.playable()):
		if id == "kitchen":
			continue
		_load(id)
		var drops: Array[Vector2] = _drops()
		assert_true(not drops.is_empty(), "%s: sin ningún borde del que caer" % id)
		for drop: Vector2 in drops:
			_check_fall(drop.x, drop.y)


# Hasta tres bordes (avance y lado) con el vacío al costado, separados entre sí.
func _drops() -> Array[Vector2]:
	var found: Array[Vector2] = []
	var offset: float = 0.0
	while offset < _track.length() and found.size() < 3:
		for side: float in [-1.0, 1.0]:
			var open: bool = not _is_near_ramp(offset)
			for distance: float in [20.0, 30.0, 40.0]:
				var there: Vector3 = _track.point_at(offset) \
						+ _track.side_at(offset) * side * distance + Vector3.UP * 2.0
				open = open and not _world.raycast(there,
						there + Vector3.DOWN * (_track.fall_depth + 6.0)).hit
			if open:
				found.append(Vector2(offset, side))
				offset += 500.0
				break
		offset += 20.0
	return found


func _check_fall(offset: float, side: float) -> void:
	var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	VehicleMotion.place(vehicle, _track.point_at(offset), _track.side_at(offset) * side,
			_config.ground_tuning, simulation.config.participants[0].stats, _world)
	vehicle.track_offset = offset
	vehicle.linear_velocity = _track.side_at(offset) * side * 40.0
	var input := VehicleInput.new()
	input.throttle = 1.0
	var name: String = "caída en %.0f, lado %+.0f" % [offset, side]
	var seen: Array[int] = []
	for tick: int in 400:
		var fell: bool = vehicle.falling
		for event: RaceEvent in simulation.step({0: input} as Dictionary[int, VehicleInput]):
			if event.type in [RaceEvent.Type.WRECKED, RaceEvent.Type.RESPAWN_STARTED,
					RaceEvent.Type.RESPAWNED]:
				seen.append(event.type)
			if event.type == RaceEvent.Type.RESPAWN_STARTED:
				assert_true(fell, name + ": venía cayendo")
				assert_equal(event.value, VehicleState.RespawnCause.FALL, name + ": causa")
				assert_equal(vehicle.integrity, 0, name + ": destruido")
				var below: SimHit = _world.raycast(event.position,
						event.position + Vector3.DOWN * 3.0)
				assert_true(below.hit, "%s: a %.1f de altura no hay suelo debajo"
						% [name, event.position.y])
			if event.type == RaceEvent.Type.RESPAWNED:
				assert_equal(vehicle.integrity, VehicleState.MAX_INTEGRITY, name + ": sano")
				assert_true(not vehicle.falling, name + ": ya no cae")
		if RaceEvent.Type.RESPAWNED in seen:
			break
	assert_equal(seen, [RaceEvent.Type.WRECKED, RaceEvent.Type.RESPAWN_STARTED,
			RaceEvent.Type.RESPAWNED] as Array[int], name)


func test_plan_and_slopes_are_drivable() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		_check_plan(id)


func _check_plan(id: String) -> void:
	var tightest: float = INF
	var steepest: float = 0.0
	var offset: float = 0.0
	while offset < _track.length():
		var a: Vector3 = _track.point_at(offset - 4.0)
		var b: Vector3 = _track.point_at(offset)
		var c: Vector3 = _track.point_at(offset + 4.0)
		var first := Vector2(b.x - a.x, b.z - a.z)
		var second := Vector2(c.x - b.x, c.z - b.z)
		var turn: float = absf(first.angle_to(second))
		if turn > 0.001:
			tightest = minf(tightest, (first.length() + second.length()) * 0.5 / turn)
		steepest = maxf(steepest, absf(c.y - a.y) / (first.length() + second.length()))
		offset += 1.0
	assert_true(tightest >= 40.0, "%s: radio de %.1f" % [id, tightest])
	assert_true(steepest <= 0.25, "%s: pendiente de %.3f" % [id, steepest])


## Sin barandas: desde el eje hasta fuera de la calzada no hay nada que choque.
func test_road_edges_are_open() -> void:
	for id: String in shard(TrackRegistry.playable()):
		_load(id)
		var offsets: Array[float] = []
		if id == "kitchen":
			for zone: Dictionary in Kitchen.LOOSE_ZONES:
				if zone["zone"] != "floor":
					continue
				var offset: float = zone["from"]
				while offset <= float(zone["to"]):
					offsets.append(offset)
					offset += 6.0
		else:
			var offset: float = 0.0
			while offset < _track.length():
				if absf(_track.point_at(offset).y) < 0.01 and not _is_near_ramp(offset):
					offsets.append(offset)
				offset += 6.0
		_check_edges(id, offsets)


func _check_edges(id: String, offsets: Array[float]) -> void:
	var tuning: VehicleTuning = _config.ground_tuning
	var blocked := PackedStringArray()
	for offset: float in offsets:
		var center: Vector3 = _track.point_at(offset) + Vector3.UP * tuning.ride_height
		for side: float in [-1.0, 1.0]:
			var motion: Vector3 = _track.side_at(offset) * side * 14.0
			if _world.sweep_sphere(center, motion, tuning.collision_radius).hit:
				blocked.append("%.0f" % offset)
			var there: Vector3 = center + motion
			var ground: SimHit = _world.raycast(there, there + Vector3.DOWN * 3.0)
			if not ground.hit or absf(ground.position.y) > 0.05:
				blocked.append("%.0f sin piso a ras" % offset)
	assert_true(not offsets.is_empty() and blocked.is_empty(),
			"%s: borde cerrado en %s" % [id, ", ".join(blocked.slice(0, 6))])


## Cruza la calzada de lado a lado en ángulo y a fondo, en piso, mesa y mesada.
func test_kitchen_car_leaves_and_returns_without_a_step() -> void:
	_load("kitchen")
	for start: float in [130.0, 2200.0, 3330.0]:
		var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		# Mide escalones: un obstáculo suelto en el camino también frenaría.
		simulation.state.movables.clear()
		var heading: Vector3 = _track.direction_at(start).rotated(Vector3.UP, -0.5)
		var from: Vector3 = _track.point_at(start) - _track.side_at(start) * 14.0
		VehicleMotion.place(vehicle, from, heading, _config.ground_tuning,
				simulation.config.participants[0].stats, _world)
		vehicle.track_offset = start
		var quick: float = 60.0 * _config.ground_tuning.speed_scale
		vehicle.linear_velocity = heading * quick
		var input := VehicleInput.new()
		input.throttle = 1.0
		var inputs: Dictionary[int, VehicleInput] = {0: input}
		var slowest: float = quick
		var bumpiest: float = 0.0
		var height: float = vehicle.position.y
		# El mismo recorrido que antes, en menos pasos.
		for tick: int in int(60.0 / _config.ground_tuning.speed_scale):
			simulation.step(inputs)
			slowest = minf(slowest,
					Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length())
			bumpiest = maxf(bumpiest, absf(vehicle.position.y - height))
		var across: float = (vehicle.position - _track.point_at(vehicle.track_offset)) \
				.dot(_track.side_at(vehicle.track_offset))
		assert_true(across > 10.0, "no cruzó en %.0f: %.1f" % [start, across])
		assert_true(slowest > quick * 5.0 / 6.0, "se frenó en %.0f: %.1f" % [start, slowest])
		assert_true(bumpiest < 0.3, "escalón en %.0f: %.2f" % [start, bumpiest])


func test_kitchen_has_two_repairs_per_height() -> void:
	_load("kitchen")
	var per_height: Dictionary[int, int] = {}
	for spot: CapsuleSpot in _track.capsules:
		if spot.type == CapsuleSpot.Type.REPAIR:
			var relative: float = spot.position.y \
					- _track.point_at(_track.closest_offset(spot.position)).y
			var key: int = roundi(relative)
			per_height[key] = per_height.get(key, 0) + 1
	assert_equal(per_height.size(), TrackBuilder.CAPSULE_HEIGHTS.size(), "alturas")
	# Dos a ras del suelo y cuatro repartidas entre las tres alturas de vuelo.
	var flying: int = 0
	for key: int in per_height:
		if key == roundi(TrackBuilder.CAPSULE_HEIGHTS[0]):
			assert_equal(per_height[key], 2, "reparaciones a ras")
		else:
			flying += per_height[key]
	assert_equal(flying, 4, "reparaciones en el aire")
	assert_true(_track.capsules.size() < 400, "cápsulas: %d" % _track.capsules.size())


## Lejos de su tramo, el avance pasa al más cercano sin contar controles.
func test_kitchen_relocation_does_not_count_checkpoints() -> void:
	_load("kitchen")
	var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.checkpoints_passed = 1
	vehicle.track_offset = 100.0
	var target: float = _track.checkpoints[2] - 30.0
	vehicle.position = _track.point_at(target) + Vector3.UP * _config.ground_tuning.ride_height
	vehicle.linear_velocity = Vector3.ZERO
	var events: Array[RaceEvent] = []
	# El paso siguiente es de búsqueda para este vehículo.
	simulation.state.tick = RaceProgress.RELOCATE_TICKS - 1
	for tick: int in 1:
		simulation.state.tick += 1
		RaceProgress.update(simulation.state, simulation.config, _track, vehicle, events)
	assert_true(absf(_track.offset_delta(target, vehicle.track_offset)) < 2.0,
			"quedó en %.0f, se esperaba %.0f" % [vehicle.track_offset, target])
	assert_equal(vehicle.checkpoints_passed, 1, "controles")
	assert_true(events.is_empty(), "avisos al reubicar")
	var offset: float = vehicle.track_offset
	while offset < _track.checkpoints[2] + 5.0:
		offset += 1.0
		simulation.state.tick += 1
		vehicle.position = _track.point_at(offset) + Vector3.UP
		RaceProgress.update(simulation.state, simulation.config, _track, vehicle, events)
	assert_equal(vehicle.checkpoints_passed, 1, "no cuenta el que no toca")
	assert_true(events.size() == 1
			and events[0].type == RaceEvent.Type.CHECKPOINT_MISSED, "aviso de control saltado")


# Lleva el vehículo en línea recta por los puntos, a 60 u/s, solo con las reglas de avance.
func _travel(simulation: RaceSimulation, points: Array[Vector3]) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	var vehicle: VehicleState = simulation.state.vehicles[0]
	for point: Vector3 in points:
		var target := Vector3(point.x, vehicle.position.y, point.z)
		while vehicle.position.distance_to(target) > 0.01:
			var before: Vector3 = vehicle.position
			vehicle.position = before.move_toward(target, 1.0)
			vehicle.linear_velocity = (vehicle.position - before) / SimClock.TICK_DELTA
			simulation.state.tick += 1
			RaceProgress.update(simulation.state, simulation.config, _track, vehicle, events)
	return events


# En la recta de salida, antes de la primera curva en U (x = 190, z de 175 a 91).
func _before_the_turn(category: VehicleState.Category) -> RaceSimulation:
	var simulation: RaceSimulation = _solo(category)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.position = Vector3(140, 8.0 if category == VehicleState.Category.AIR else 1.15, 175)
	vehicle.track_offset = _track.closest_offset(Vector3(140, 0, 175))
	vehicle.checkpoints_passed = 1
	for index: int in range(1, _track.checkpoints.size()):
		vehicle.checkpoints_passed += int(_track.checkpoints[index] <= vehicle.track_offset)
	return simulation


func test_kitchen_shortcut_must_go_back_to_the_exit() -> void:
	_load("kitchen")
	for category: VehicleState.Category in CATEGORIES:
		var simulation: RaceSimulation = _before_the_turn(category)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		var events: Array[RaceEvent] = _travel(simulation,
				[Vector3(140, 0, 91), Vector3(120, 0, 91)])
		assert_true(vehicle.must_return and vehicle.checkpoint_missed, "acortar no se marca")
		assert_equal(events.filter(func(event: RaceEvent) -> bool:
				return event.type == RaceEvent.Type.CHECKPOINT_MISSED).size(), 1, "un aviso")
		var exit: float = vehicle.exit_offset
		assert_true(absf(exit - _track.closest_offset(Vector3(140, 0, 175))) < 6.0, "salida")
		var passed: int = vehicle.checkpoints_passed
		# Seguir de largo por el tramo ganado no suma controles ni mejora el puesto.
		var ranked: float = RaceProgress.segment_distance(vehicle, _track)
		_travel(simulation, [Vector3(100, 0, 60), Vector3(100, 0, 40), Vector3(120, 0, 7)])
		assert_equal(vehicle.checkpoints_passed, passed, "suma controles sin volver")
		assert_equal(RaceProgress.segment_distance(vehicle, _track), ranked, "mejora el puesto")
		# Reaparecer tampoco conserva lo ganado.
		var other: VehicleState = vehicle.duplicate_state()
		Respawn.begin(other, VehicleState.RespawnCause.WRECK, _track)
		assert_equal(other.respawn_offset, exit, "desarmarse conserva el atajo")
		assert_true(not other.must_return and not other.checkpoint_missed, "sigue marcado")
		# Vuelve por donde salió y hace el tramo completo.
		_travel(simulation, [Vector3(120, 0, 91), Vector3(130, 0, 175), Vector3(150, 0, 175)])
		assert_true(not vehicle.must_return and not vehicle.checkpoint_missed, "no se libera")
		var route: Array[Vector3] = []
		var offset: float = vehicle.track_offset
		var target: float = _track.closest_offset(Vector3(120, 0, 91))
		while offset < target:
			offset += 2.0
			route.append(_track.point_at(offset))
		_travel(simulation, route)
		var expected: int = 1
		for index: int in range(1, _track.checkpoints.size()):
			expected += int(_track.checkpoints[index] <= vehicle.track_offset)
		assert_equal(vehicle.checkpoints_passed, expected, "controles tras volver")


# Un corte que ahorra menos de 100 u vale, y cuenta el control que quedó en medio.
func test_kitchen_small_cut_counts_its_checkpoints() -> void:
	_load("kitchen")
	for category: VehicleState.Category in CATEGORIES:
		var simulation: RaceSimulation = _before_the_turn(category)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		vehicle.position.x = 172.0
		vehicle.track_offset = _track.closest_offset(Vector3(172, 0, 175))
		# El control de los 280 queda antes de este punto.
		vehicle.checkpoints_passed = 2
		_travel(simulation, [Vector3(172, 0, 91), Vector3(140, 0, 91)])
		assert_true(not vehicle.must_return and not vehicle.checkpoint_missed, "castiga el corte")
		var expected: int = 1
		for index: int in range(1, _track.checkpoints.size()):
			expected += int(_track.checkpoints[index] <= vehicle.track_offset)
		assert_equal(vehicle.checkpoints_passed, expected, "controles del corte")


func test_kitchen_leaving_without_gaining_is_allowed() -> void:
	_load("kitchen")
	for category: VehicleState.Category in CATEGORIES:
		var simulation: RaceSimulation = _before_the_turn(category)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		vehicle.position.x = 20.0
		vehicle.track_offset = _track.closest_offset(Vector3(20, 0, 175))
		_travel(simulation, [Vector3(40, 0, 198), Vector3(130, 0, 198)])
		assert_true(vehicle.exit_offset >= 0.0, "no detecta la salida")
		# Por fuera de la curva se recorre más, no menos.
		_travel(simulation, [Vector3(155, 0, 175), Vector3(174, 0, 175)])
		assert_true(vehicle.exit_offset < 0.0 and not vehicle.must_return
				and not vehicle.checkpoint_missed, "castiga una salida sin ventaja")
