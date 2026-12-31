extends "res://tests/base_test.gd"
## Modo batalla (RF-103 a RF-107): inicio al azar, eliminación, desarmes, puesto, final,
## cápsulas, bordes, armas en la arena y bots.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")

const SPACE: VehicleState.Category = VehicleState.Category.SPACE
const ARENA := Rect2(-300.0, -300.0, 600.0, 600.0)

var _fixture: Fixture
var _built: TrackBuilder


func after_each() -> void:
	if _fixture != null:
		_fixture.dispose()
		_fixture = null
	if _built != null:
		_built.free()
		_built = null


# Suelo plano convertido en arena, con 48 salidas y una grilla de cápsulas.
func _flat() -> void:
	_fixture = Fixture.create_flat()
	var track: TrackDefinition = _fixture.track
	track.arena = ARENA
	track.spawns.clear()
	for index: int in 48:
		track.spawns.append(Transform3D(Basis.IDENTITY,
				Vector3(-210.0 + (index % 8) * 60.0, 0.0, -150.0 + floori(index / 8.0) * 60.0)))
	for index: int in 440:
		var airborne: bool = index >= 260
		var at: int = index - 260 if airborne else index
		var spot := CapsuleSpot.new(Vector3(-280.0 + (at % 20) * 28.0, 7.0 if airborne else 1.2,
				-280.0 + floori(at / 20.0) * 28.0),
				CapsuleSpot.Type.REPAIR if at % 10 == 0 else CapsuleSpot.Type.POWERUP)
		spot.airborne = airborne
		track.capsules.append(spot)


func _battle(participants: int, category: VehicleState.Category = Helper.GROUND,
		race_seed: int = 1, bots: bool = false) -> RaceSimulation:
	var config: RaceConfig = Helper.RaceSetup.create(participants, category, bots)
	config.race_seed = race_seed
	config.countdown_ticks = 0
	config.use_battle()
	var simulation := RaceSimulation.new(config, _fixture.world, _fixture.track)
	simulation.start()
	return simulation


# Coloca un vehículo quieto en el punto, mirando hacia forward.
func _put(simulation: RaceSimulation, id: int, point: Vector3,
		forward: Vector3 = Vector3.FORWARD) -> VehicleState:
	var vehicle: VehicleState = simulation.state.vehicles[id]
	var tuning: VehicleTuning = simulation.config.tuning_for(vehicle.category)
	if vehicle.category != Helper.GROUND:
		vehicle.flight_height = simulation.config.tuning_for(vehicle.category).spawn_heights[0]
		point.y = vehicle.flight_height
	VehicleMotion.place(vehicle, point, forward, tuning,
			simulation.config.participants[id].stats, simulation.world)
	return vehicle


func _hit(simulation: RaceSimulation, target: int, source: int, damage: int,
		events: Array[RaceEvent]) -> void:
	var vehicle: VehicleState = simulation.state.vehicles[target]
	vehicle.immunity_ticks = 0
	Damage.apply_hit(simulation.state, simulation.track, vehicle, damage, source,
			&"guided_missile", events)


func test_needs_two_participants() -> void:
	_flat()
	var config: RaceConfig = Helper.RaceSetup.create(1, Helper.GROUND)
	config.use_battle()
	assert_true(not config.validate().is_empty(), "con uno no hay batalla")


func test_start_is_random_and_apart() -> void:
	_flat()
	var places: Array[PackedVector3Array] = []
	for race_seed: int in [1, 1, 2]:
		var simulation: RaceSimulation = _battle(16, Helper.GROUND, race_seed)
		var points := PackedVector3Array()
		for vehicle: VehicleState in simulation.state.vehicles:
			for other: Vector3 in points:
				assert_true(vehicle.position.distance_to(other) > 40.0, "juntos")
			points.append(vehicle.position)
		places.append(points)
	assert_equal(places[1], places[0], "misma semilla, mismos lugares")
	assert_true(places[2] != places[0], "otra semilla, otros lugares")


func test_elimination_without_respawn() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(3)
	Helper.run(simulation, 1)
	var victim: VehicleState = _put(simulation, 1, Vector3(0, 0, 0))
	victim.inventory = PackedInt32Array([Helper.MISSILE])
	victim.integrity = 10
	var events: Array[RaceEvent] = []
	_hit(simulation, 1, 0, 40, events)
	_hit(simulation, 1, 0, 40, events)
	assert_equal(Helper.count(events, RaceEvent.Type.WRECKED, 1), 1, "desarmado una vez")
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 0, "sin reaparición")
	assert_equal(victim.eliminated_tick, simulation.state.tick, "paso de eliminación")
	assert_true(victim.inventory.is_empty() and not victim.is_active(), "fuera")
	var at: Vector3 = victim.position
	var input := VehicleInput.new()
	input.respawn = true
	input.throttle = 1.0
	input.use_powerup = true
	events = Helper.run(simulation, 300, {1: input})
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWNED, 1), 0, "no vuelve")
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED, 1), 0, "no recoge")
	assert_equal(victim.position, at, "no se mueve")


func test_manual_and_stuck_respawn_do_nothing() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(2)
	var vehicle: VehicleState = _put(simulation, 0, Vector3(0, 0, 0))
	_fixture.add_box(Vector3(0, 3, -3), Vector3(20, 6, 1))
	var input := VehicleInput.new()
	input.throttle = 1.0
	input.respawn = true
	var events: Array[RaceEvent] = Helper.run(simulation, 400, {0: input})
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 0, "ni a pedido ni trabado")
	assert_equal(vehicle.respawn_ticks, 0, "sigue en juego")


func test_kills() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(5)
	Helper.run(simulation, 1)
	var vehicles: Array[VehicleState] = simulation.state.vehicles
	var events: Array[RaceEvent] = []
	vehicles[1].integrity = 5
	_hit(simulation, 1, 0, 40, events)
	assert_equal(vehicles[0].kills, 1, "por arma")
	vehicles[2].integrity = 1
	vehicles[2].immunity_ticks = 0
	Damage.apply_bump(simulation.state, simulation.track, vehicles[2], 5, 3,
			vehicles[2].position, events)
	assert_equal(vehicles[3].kills, 1, "por choque")
	assert_true(vehicles[2].is_eliminated(), "eliminado por choque")
	# Lo que dejó sigue contando aunque su autor ya no esté.
	vehicles[3].integrity = 5
	_hit(simulation, 3, 1, 40, events)
	assert_equal(vehicles[1].kills, 1, "autor eliminado")
	vehicles[4].position.y = -100.0
	events = Helper.run(simulation, 1)
	assert_true(vehicles[4].is_eliminated(), "fuera del mundo")
	assert_equal(events.filter(func(event: RaceEvent) -> bool:
		return event.type == RaceEvent.Type.WRECKED)[0].other_id, -1, "sin atacante")


func test_rank() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(6)
	var vehicles: Array[VehicleState] = simulation.state.vehicles
	vehicles[1].integrity = 50
	vehicles[2].kills = 1
	vehicles[2].integrity = 10
	vehicles[3].eliminated_tick = 100
	vehicles[4].eliminated_tick = 200
	vehicles[5].eliminated_tick = 200
	vehicles[5].kills = 2
	Battle.rank(simulation.state)
	assert_equal(vehicles.map(func(vehicle: VehicleState) -> int: return vehicle.race_position),
			[2, 3, 1, 6, 5, 4], "desarmes, integridad y después supervivencia")


func test_ends_with_one_standing() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(3)
	Helper.run(simulation, 1)
	var events: Array[RaceEvent] = []
	simulation.state.vehicles[0].integrity = 1
	simulation.state.vehicles[2].integrity = 1
	_hit(simulation, 0, 1, 40, events)
	Helper.run(simulation, 1)
	assert_equal(simulation.state.phase, RaceState.Phase.RUNNING, "quedan dos")
	_hit(simulation, 2, 1, 40, events)
	events = Helper.run(simulation, 1)
	assert_equal(simulation.state.phase, RaceState.Phase.FINISHED, "queda uno")
	assert_equal(Helper.count(events, RaceEvent.Type.RACE_FINISHED), 1, "avisa")
	assert_equal(simulation.state.vehicles[1].race_position, 1, "gana")
	assert_equal(simulation.state.vehicles[2].race_position, 2, "resistió más")


func test_ends_by_time() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(3)
	assert_equal(simulation.config.max_ticks, 14400, "4 minutos")
	simulation.config.max_ticks = 30
	simulation.state.vehicles[2].kills = 1
	Helper.run(simulation, 60)
	assert_equal(simulation.state.phase, RaceState.Phase.FINISHED, "por tiempo")
	assert_equal(simulation.state.tick, 30, "paso final")
	assert_equal(simulation.state.vehicles[2].race_position, 1, "más desarmes")


func test_capsules_move() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(2)
	var track: TrackDefinition = simulation.track
	var ticks: PackedInt32Array = simulation.state.capsule_ticks
	var active: Array[int] = [0, 0]
	var repairs: Array[int] = [0, 0]
	var visible: int = 0
	for index: int in ticks.size():
		if ticks[index] == PowerupSystem.VACANT:
			continue
		var kind: int = int(track.capsules[index].airborne)
		active[kind] += 1
		repairs[kind] += int(track.capsules[index].type == CapsuleSpot.Type.REPAIR)
		visible += int(ticks[index] == 0)
		assert_true(ticks[index] <= PowerupSystem.BATTLE_STAGGER_TICKS, "escalonada")
	assert_equal(active, [48, 32] as Array[int], "activas")
	assert_equal(repairs, [5, 3] as Array[int], "de reparación")
	assert_true(visible > 15 and visible < 40, "visibles al empezar: %d" % visible)
	var chosen: int = -1
	for index: int in ticks.size():
		if ticks[index] == 0 and not track.capsules[index].airborne \
				and track.capsules[index].type == CapsuleSpot.Type.POWERUP:
			chosen = index
			break
	var before: PackedInt32Array = ticks.duplicate()
	_put(simulation, 0, track.capsules[chosen].position)
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED, 0), 1, "recoge")
	ticks = simulation.state.capsule_ticks
	assert_equal(ticks[chosen], PowerupSystem.VACANT, "su lugar queda vacante")
	var moved: int = -1
	for index: int in ticks.size():
		if before[index] == PowerupSystem.VACANT and ticks[index] != PowerupSystem.VACANT:
			moved = index
	assert_true(moved >= 0 and moved != chosen, "en otro lugar")
	var spot: CapsuleSpot = track.capsules[moved]
	assert_true(not spot.airborne and spot.type == CapsuleSpot.Type.POWERUP, "misma clase")
	assert_equal(ticks[moved], PowerupSystem.BATTLE_MOVE_TICKS, "en 1 segundo")
	for vehicle: VehicleState in simulation.state.vehicles:
		assert_true(vehicle.position.distance_to(spot.position)
				> PowerupSystem.BATTLE_CLEARANCE, "lejos")
	Helper.run(simulation, PowerupSystem.BATTLE_MOVE_TICKS)
	assert_equal(simulation.state.capsule_ticks[moved], 0, "aparece")


func test_arena_holds_every_category() -> void:
	_flat()
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR, SPACE]:
		var simulation: RaceSimulation = _battle(3, category)
		_put(simulation, 0, Vector3(270, 0, 0), Vector3.RIGHT)
		_put(simulation, 1, Vector3(270, 0, -270), Vector3(1, 0, -1).normalized())
		_put(simulation, 2, Vector3(0, 0, 270), Vector3.BACK)
		var input := VehicleInput.new()
		input.throttle = 1.0
		var inside: bool = true
		for tick: int in 300:
			Helper.run(simulation, 1, {0: input, 1: input, 2: input})
			for vehicle: VehicleState in simulation.state.vehicles:
				inside = inside and ARENA.grow(0.01).has_point(
						Vector2(vehicle.position.x, vehicle.position.z))
		assert_true(inside, "categoría %d dentro" % category)
		if category == Helper.AIR:
			for vehicle: VehicleState in simulation.state.vehicles:
				assert_true(absf(vehicle.position.x) < 299.0 and absf(vehicle.position.z) < 299.0,
						"el avión da la vuelta %s" % vehicle.position)


func test_corner_frame_limits_both_axes() -> void:
	var frame: ArenaBounds.Frame = ArenaBounds.frame(ARENA, Vector3(299, 5, 299), 4.0)
	assert_true(frame.side.x > 0.5 and frame.side.z > 0.5, "apunta a la esquina")
	frame = ArenaBounds.frame(ARENA, Vector3(-299, 5, 0), 4.0)
	assert_equal(frame.side, Vector3.LEFT, "la pared más cercana")
	assert_near((Vector3(-299, 0, 0) - frame.center).dot(frame.side), 299.0, 0.01, "lateral")
	assert_equal(frame.along.cross(Vector3.UP), frame.side, "costado del rumbo")


func test_missile_picks_the_closest_in_the_cone_and_chases_it() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(4)
	var user: VehicleState = _put(simulation, 0, Vector3(0, 0, 0))
	_put(simulation, 1, Vector3(40, 0, -80))
	_put(simulation, 2, Vector3(0, 0, -200))
	_put(simulation, 3, Vector3(0, 0, 30))
	assert_equal(Missiles.arena_target(simulation.state, user), 1, "delante y en alcance")
	assert_equal(Missiles.arena_target(simulation.state, user, true), 3, "atrás")
	user.inventory = PackedInt32Array([Helper.MISSILE])
	var input := VehicleInput.new()
	input.use_powerup = true
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {0: input})
	assert_equal(simulation.state.missiles[0].target_id, 1, "objetivo")
	events = Helper.run(simulation, 90)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "lo alcanza")


func test_emp_and_airstrike_targets() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(6)
	var user: VehicleState = _put(simulation, 0, Vector3(0, 0, 0))
	for index: int in range(1, 6):
		_put(simulation, index, Vector3(0, 0, -30.0 * index))
	var names := func(vehicle: VehicleState) -> int: return vehicle.id
	assert_equal(Emp.targets(simulation.state, user, true).map(names), [1, 2], "a menos de 80")
	assert_equal(Airstrike.targets(simulation.state, user, true).map(names), [1, 2, 3],
			"los tres más cercanos")
	simulation.state.vehicles[1].eliminated_tick = 1
	assert_equal(Airstrike.targets(simulation.state, user, true).map(names), [2, 3, 4],
			"solo en pie")


func test_own_mine_never_triggers() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(2)
	var owner: VehicleState = _put(simulation, 0, Vector3(0, 0, 0))
	_put(simulation, 1, Vector3(200, 0, 200))
	Mines.drop(simulation.state, simulation.config, simulation.world, owner, Helper.MINES)
	var mine: Vector3 = simulation.state.hazards[0].position
	Helper.run(simulation, 120)
	owner.position = mine
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.EXPLOSION), 0, "no explota")
	assert_equal(owner.integrity, 100, "intacto")


func test_air_cannon_reaches_far() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(2, Helper.AIR)
	_put(simulation, 0, Vector3(0, 0, 100))
	var target: VehicleState = _put(simulation, 1, Vector3(0, 0, 25))
	var def: PowerupDef = simulation.config.powerups[Helper.CANNON]
	assert_true(def.gravity_for(Helper.AIR) < def.gravity_for(Helper.GROUND), "cae menos")
	var shell := MissileState.new()
	var position: Vector3 = Vector3(0, target.position.y + 0.5, 100)
	shell.direction = Vector3.FORWARD
	while position.z > target.position.z:
		position += Cannon.fly(shell, def, Helper.AIR)
	assert_true(absf(position.y - target.position.y) < 1.7, "a 75 u cae %.2f" % position.y)


# Arena real: bots de cada categoría hasta el final, sin reapariciones.
func test_bot_battle_for_each_category() -> void:
	_built = TrackRegistry.scene(TrackRegistry.arena_of("bedroom")).instantiate() as TrackBuilder
	(Engine.get_main_loop() as SceneTree).root.add_child(_built)
	var definition: TrackDefinition = _built.build()
	var world: SimWorld = _built.create_world()
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR, SPACE]:
		var config: RaceConfig = Helper.RaceSetup.create(8, category, true)
		config.race_seed = 3
		config.use_battle()
		var simulation := RaceSimulation.new(config, world, definition)
		var events: Array[RaceEvent] = simulation.start()
		while simulation.state.phase != RaceState.Phase.FINISHED:
			events.append_array(simulation.step({}))
		var name: String = "categoría %d" % category
		assert_true(Battle.alive(simulation.state) < 8, name + ": hay eliminados")
		assert_equal(Helper.count(events, RaceEvent.Type.WRECKED),
				8 - Battle.alive(simulation.state), name + ": un desarme por eliminado")
		assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED), 0,
				name + ": sin reapariciones")
		assert_true(Helper.count(events, RaceEvent.Type.POWERUP_USED) > 10, name + ": usan armas")


func test_battle_is_deterministic() -> void:
	_flat()
	var first: RaceSimulation = _battle(8, Helper.GROUND, 5, true)
	Helper.run(first, 900)
	var saved: RaceState = first.state.duplicate_state()
	Helper.run(first, 600)
	var expected: String = first.state.digest()
	var second: RaceSimulation = _battle(8, Helper.GROUND, 5, true)
	Helper.run(second, 1500)
	assert_equal(second.state.digest(), expected, "misma semilla")
	first.state = saved
	Helper.run(first, 600)
	assert_equal(first.state.digest(), expected, "repetición desde una copia")


func test_autopilot_drives() -> void:
	_flat()
	var simulation: RaceSimulation = _battle(2)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	var memory := BotMemory.new()
	var from: Vector3 = vehicle.position
	for tick: int in 120:
		var input: VehicleInput = BotArena.autopilot(vehicle, simulation.state, simulation.config,
				simulation.track, simulation.world, memory)
		Helper.run(simulation, 1, {0: input})
	assert_true(vehicle.position.distance_to(from) > 20.0, "se mueve")
