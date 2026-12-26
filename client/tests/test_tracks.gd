extends "res://tests/base_test.gd"
## Validación de las pistas registradas (especificación técnica 5.4).

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")

const CATEGORIES: Array[VehicleState.Category] = [
	VehicleState.Category.GROUND, VehicleState.Category.AIR,
]
## Separación entre las muestras de la línea de carrera.
const STEP: float = 1.5
## Punto en que empieza la rampa de cada pista, y su largo.
const RAMPS: Dictionary[String, Vector3] = {
	"test_track": Vector3(41, 0, -41), "kitchen": Vector3(-24, 0, 5),
}
const RAMP_LENGTH: float = 14.0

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
	_config = RaceSetup.create(8, VehicleState.Category.GROUND)


func test_curve_is_closed_and_checkpoints_ordered() -> void:
	for id: String in TrackRegistry.SCENES:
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
		assert_equal(_track.spawns.size(), 8, "%s: salidas" % id)


func test_spawns_and_respawns_are_on_ground_and_free() -> void:
	for id: String in TrackRegistry.SCENES:
		_load(id)
		for category: VehicleState.Category in CATEGORIES:
			var tuning: VehicleTuning = _config.tuning_for(category)
			for index: int in 8:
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
					if not _is_near_ramp(id, offset):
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
	if tuning.category == VehicleState.Category.AIR:
		center.y += tuning.flight_height
	else:
		var ground: SimHit = _world.raycast(point + Vector3.UP * 3.0, point + Vector3.DOWN * 3.0)
		assert_true(ground.hit and ground.normal.y > VehicleMotion.FLOOR_NORMAL_Y,
				where + " sin suelo")
		center = ground.position + Vector3.UP * tuning.ride_height
	assert_true(not _world.overlap_sphere(center, tuning.collision_radius).hit,
			where + " dentro de geometría")


func test_capsules_are_reachable_and_free() -> void:
	for id: String in TrackRegistry.SCENES:
		_load(id)
		assert_true(not _track.capsules.is_empty(), "%s: sin cápsulas" % id)
		for spot: CapsuleSpot in _track.capsules:
			var offset: float = _track.closest_offset(spot.position)
			var relative: Vector3 = spot.position - _track.point_at(offset)
			var lateral: float = relative.dot(_track.side_at(offset))
			assert_true(absf(lateral) < _track.half_width - 1.0 and relative.y > 0.5
					and relative.y <= _track.corridor_max_height,
					"%s: cápsula inalcanzable en %s" % [id, spot.position])
			assert_true(not _world.overlap_sphere(spot.position, 0.8).hit,
					"%s: cápsula dentro de geometría en %s" % [id, spot.position])


## La línea que sigue PathFollower (la central) no puede tener obstáculos. La rampa es
## parte del suelo: solo cuentan los contactos que no lo sean.
func test_race_lines_are_clear() -> void:
	for id: String in TrackRegistry.SCENES:
		_load(id)
		for category: VehicleState.Category in CATEGORIES:
			var tuning: VehicleTuning = _config.tuning_for(category)
			var height: float = tuning.flight_height \
					if category == VehicleState.Category.AIR else tuning.ride_height + 0.3
			var offset: float = 0.0
			var blocked := PackedStringArray()
			while offset < _track.length():
				var from: Vector3 = _track.point_at(offset) + Vector3.UP * height
				var to: Vector3 = _track.point_at(offset + STEP) + Vector3.UP * height
				var hit: SimHit = _world.sweep_sphere(from, to - from, tuning.collision_radius)
				var overlap: SimHit = _world.overlap_sphere(from, tuning.collision_radius)
				for found: SimHit in [hit, overlap]:
					if found.hit and found.normal.y < VehicleMotion.FLOOR_NORMAL_Y \
							and not (category == VehicleState.Category.GROUND
								and _is_near_ramp(id, offset)):
						blocked.append("%.0f %s" % [offset, from])
						break
				offset += STEP
			assert_true(blocked.is_empty(), "%s: línea %d obstruida en %s"
					% [id, category, ", ".join(blocked.slice(0, 4))])


# La rampa es suelo, pero su escalón final queda a la altura de un auto que ya la subió.
func _is_near_ramp(id: String, offset: float) -> bool:
	var past: float = _track.offset_delta(_track.closest_offset(RAMPS[id]), offset)
	return past > -8.0 and past < RAMP_LENGTH + 12.0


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
	assert_true(_track.length() > 2100.0 and _track.length() < 2400.0,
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
		assert_true(seconds >= 70.0 and seconds <= 85.0, "vuelta de %.1f s" % seconds)


func test_kitchen_slow_car_gets_past_the_ramp() -> void:
	_load("kitchen")
	var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var start: float = _track.closest_offset(RAMPS["kitchen"])
	# Parado al pie de la rampa: el peor caso.
	VehicleMotion.place(vehicle, _track.point_at(start - 2.0), _track.direction_at(start),
			_config.ground_tuning, simulation.config.participants[0].stats, _world)
	vehicle.track_offset = start - 2.0
	for tick: int in 240:
		_drive(simulation)
	assert_true(vehicle.track_offset > start + RAMP_LENGTH + 5.0, "trabado en la rampa")


func test_kitchen_fall_from_table_respawns() -> void:
	_load("kitchen")
	var simulation: RaceSimulation = _solo(VehicleState.Category.GROUND)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var offset: float = _track.closest_offset(Vector3(-30, 30, 105))
	VehicleMotion.place(vehicle, _track.point_at(offset), _track.side_at(offset),
			_config.ground_tuning, simulation.config.participants[0].stats, _world)
	vehicle.track_offset = offset
	var input := VehicleInput.new()
	input.throttle = 1.0
	var inputs: Dictionary[int, VehicleInput] = {0: input}
	var cause: int = -1
	for tick: int in 180:
		for event: RaceEvent in simulation.step(inputs):
			if event.type == RaceEvent.Type.RESPAWN_STARTED and cause < 0:
				cause = event.value
	assert_equal(cause, VehicleState.RespawnCause.FALL, "caída desde la mesa")
