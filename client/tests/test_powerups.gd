extends "res://tests/base_test.gd"
## Cápsulas, inventario, probabilidades y efectos de los cuatro powerups.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

var _fixture: Fixture


func before_each() -> void:
	_fixture = Fixture.create_flat()


func after_each() -> void:
	_fixture.dispose()


func _press() -> VehicleInput:
	var input := VehicleInput.new()
	input.use_powerup = true
	return input


func _use(simulation: RaceSimulation, id: int, powerup: int) -> Array[RaceEvent]:
	simulation.state.vehicles[id].inventory = PackedInt32Array([powerup])
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {id: _press()})
	events.append_array(Helper.run(simulation, 1))
	return events


func _hit(simulation: RaceSimulation, id: int, damage: int) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	Damage.apply_hit(simulation.state, simulation.track, simulation.state.vehicles[id],
			damage, -1, &"test", events)
	return events


func _add_capsule(offset: float, type: CapsuleSpot.Type = CapsuleSpot.Type.POWERUP) -> void:
	_fixture.track.capsules.append(CapsuleSpot.new(Vector3(0, 1.2, -offset), type))


func test_capsule_grants_and_returns_after_240_ticks() -> void:
	_add_capsule(100.0)
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0)
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.POWERUP_GRANTED), 1, "otorga")
	assert_equal(vehicle.inventory.size(), 1, "inventario")
	assert_equal(simulation.state.capsule_ticks[0], 240, "desaparece")
	events = Helper.run(simulation, 240)
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED), 0, "antes de tiempo")
	events = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED), 1, "reaparece")


func test_full_inventory_consumes_capsule() -> void:
	_add_capsule(100.0)
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0)
	vehicle.inventory = PackedInt32Array([Helper.BUBBLE, Helper.TURBO])
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED), 1, "se consume")
	assert_equal(Helper.count(events, RaceEvent.Type.POWERUP_GRANTED), 0, "no otorga")
	assert_equal(vehicle.inventory, PackedInt32Array([Helper.BUBBLE, Helper.TURBO]), "igual")


func test_repair_capsule() -> void:
	_add_capsule(100.0, CapsuleSpot.Type.REPAIR)
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.run(simulation, 1)
	assert_equal(simulation.state.capsule_ticks[0], 0, "entero: no se consume")
	vehicle.integrity = 90
	Helper.run(simulation, 1)
	assert_equal(vehicle.integrity, 100, "repara sin pasar de 100")
	assert_equal(simulation.state.capsule_ticks[0], 240, "consumida")


func test_one_use_per_press_oldest_first() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.inventory = PackedInt32Array([Helper.BUBBLE, Helper.TURBO])
	var events: Array[RaceEvent] = Helper.run(simulation, 10, {0: _press()})
	assert_equal(Helper.count(events, RaceEvent.Type.POWERUP_USED), 1, "una vez")
	assert_equal(vehicle.inventory, PackedInt32Array([Helper.TURBO]), "usa el más antiguo")
	assert_true(vehicle.bubble_ticks > 0, "burbuja activa")
	Helper.run(simulation, 1)
	Helper.run(simulation, 1, {0: _press()})
	assert_true(vehicle.inventory.is_empty(), "segunda pulsación")


func test_odds_table_matches_specification() -> void:
	var odds: PowerupOdds = Helper.RaceSetup.create(1, Helper.GROUND).powerup_odds
	assert_equal(odds.front, PackedInt32Array([10, 40, 15, 35, 0]), "1 y 2")
	assert_equal(odds.middle, PackedInt32Array([35, 20, 25, 15, 5]), "3 a 5")
	assert_equal(odds.back, PackedInt32Array([30, 10, 40, 5, 15]), "6 a 8")
	for position: int in range(1, 9):
		var total: int = 0
		for weight: int in odds.band(position):
			total += weight
		assert_equal(total, 100, "franja de %d" % position)
	assert_equal(PowerupOdds.scaled_position(1, 1), 1, "solo")
	assert_equal(PowerupOdds.scaled_position(2, 2), 8, "último de 2")
	assert_equal(PowerupOdds.scaled_position(3, 4), 6, "tercero de 4")
	assert_equal(PowerupOdds.scaled_position(5, 8), 5, "carrera completa")


func test_observed_distribution_by_band() -> void:
	var odds: PowerupOdds = Helper.RaceSetup.create(1, Helper.GROUND).powerup_odds
	var random := RandomNumberGenerator.new()
	random.seed = 11
	# Sin powerups especiales: se renormaliza sobre los cuatro tipos disponibles.
	var available := PackedInt32Array([0, 1, 2, 3])
	for position: int in [1, 4, 7]:
		var seen: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])
		for index: int in 8000:
			seen[odds.roll(position, available, random)] += 1
		var weights: PackedInt32Array = odds.band(position)
		var total: float = 100.0 - weights[PowerupDef.Type.SPECIAL]
		for type: int in 4:
			assert_true(absf(seen[type] / 8000.0 - weights[type] / total) < 0.02,
					"puesto %d, tipo %d: %d" % [position, type, seen[type]])
		assert_equal(seen[4], 0, "especial no disponible")


func test_immunity_after_hit() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.linear_velocity = Vector3(0, 0, -20)
	_hit(simulation, 0, 40)
	assert_equal(vehicle.integrity, 60, "daño")
	assert_equal(vehicle.linear_velocity.z, -10.0, "mitad de velocidad")
	Helper.run(simulation, 119)
	assert_true(_hit(simulation, 0, 40).is_empty(), "inmune")
	Helper.run(simulation, 1)
	_hit(simulation, 0, 40)
	assert_equal(vehicle.integrity, 20, "vuelve a recibir")


func test_bubble_absorbs_one_hit() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	_use(simulation, 0, Helper.BUBBLE)
	var events: Array[RaceEvent] = _hit(simulation, 0, 40)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED), 1, "absorbe")
	assert_equal(vehicle.integrity, 100, "sin daño")
	assert_equal(vehicle.bubble_ticks, 0, "desaparece")
	_use(simulation, 0, Helper.BUBBLE)
	Helper.run(simulation, 300)
	assert_equal(vehicle.bubble_ticks, 0, "vence a los 300 pasos")


func test_missile_follows_rival_ahead() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	Helper.place(simulation, 0, 100.0)
	var target: VehicleState = Helper.place(simulation, 1, 150.0, 4.0)
	Helper.place(simulation, 2, 300.0)
	Helper.run(simulation, 1)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.MISSILE)
	assert_equal(events[1].type, RaceEvent.Type.MISSILE_LAUNCHED, "lanzado")
	assert_equal(events[1].other_id, 1, "objetivo inmediato")
	events = Helper.run(simulation, 120)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "impacta")
	assert_equal(target.integrity, 60, "40 de daño")
	assert_true(simulation.state.missiles.is_empty(), "desaparece")


func test_missile_without_target_follows_track_and_expires() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 100.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.MISSILE)
	assert_equal(events[1].other_id, -1, "sin objetivo")
	Helper.run(simulation, 100)
	var missile: MissileState = simulation.state.missiles[0]
	assert_true(absf(missile.position.x) < 0.1 and missile.position.z < -180.0, "recto")
	events = Helper.run(simulation, 200)
	assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DESTROYED), 1, "vida limitada")


func test_missile_hits_geometry() -> void:
	_fixture.add_box(Vector3(0, 3, -130), Vector3(30, 6, 0.5))
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 100.0)
	_use(simulation, 0, Helper.MISSILE)
	Helper.run(simulation, 60)
	assert_true(simulation.state.missiles.is_empty(), "choca con el muro")


func test_turbo_cell_accelerates_car_and_plane() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
		var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
		var forward := VehicleInput.new()
		forward.throttle = 1.0
		Helper.run(simulation, 300, {0: forward})
		var normal: float = vehicle.linear_velocity.length()
		_use(simulation, 0, Helper.TURBO)
		Helper.run(simulation, 60, {0: forward})
		assert_true(vehicle.linear_velocity.length() > normal + 4.0,
				"turbo en %d: %f a %f" % [category, normal, vehicle.linear_velocity.length()])
		Helper.run(simulation, 200, {0: forward})
		assert_true(vehicle.linear_velocity.length() < normal + 0.5, "vuelve a la máxima")


func test_glue_slows_rival_but_not_owner_at_first() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
		var owner: VehicleState = Helper.place(simulation, 0, 100.0)
		var rival: VehicleState = Helper.place(simulation, 1, 40.0)
		_use(simulation, 0, Helper.GLUE)
		var patch: GluePatch = simulation.state.glues[0]
		assert_true(patch.position.z > owner.position.z + 1.0, "queda detrás")
		assert_equal(owner.slow_ticks, 0, "no afecta al dueño")
		rival = Helper.place(simulation, 1, -patch.position.z)
		rival.linear_velocity = Vector3(0, 0, -20)
		var events: Array[RaceEvent] = Helper.run(simulation, 1)
		assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "pega")
		assert_equal(rival.slow_ticks, 120, "duración")
		assert_true(rival.linear_velocity.length() < 22.0 * 0.6 + 0.5, "más lento")
		Helper.run(simulation, 900)
		assert_true(simulation.state.glues.is_empty(), "permanece 900 pasos")


func test_bubble_absorbs_glue() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.GLUE)
	var rival: VehicleState = Helper.place(simulation, 1, -simulation.state.glues[0].position.z)
	rival.bubble_ticks = 100
	var events: Array[RaceEvent] = Helper.run(simulation, 5)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED, 1), 1, "absorbe")
	assert_equal(rival.slow_ticks, 0, "sin efecto")


func _collide(first_archetype: String, second_archetype: String,
		category: VehicleState.Category = Helper.GROUND) -> Array[float]:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
	simulation.config.participants[0].stats = Helper.RaceSetup.archetype(first_archetype)
	simulation.config.participants[1].stats = Helper.RaceSetup.archetype(second_archetype)
	var first: VehicleState = Helper.place(simulation, 0, 100.0, -0.6)
	var second: VehicleState = Helper.place(simulation, 1, 100.0, 0.6)
	var starts: Array[float] = [first.position.x, second.position.x]
	var events: Array[RaceEvent] = []
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world, events)
	return [absf(first.position.x - starts[0]), absf(second.position.x - starts[1])]


func test_collision_is_symmetric_and_weighted() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var even: Array[float] = _collide("balanced", "balanced", category)
		assert_true(even[0] > 0.1 and absf(even[0] - even[1]) < 0.001, "iguales %s" % [even])
		var mixed: Array[float] = _collide("heavy", "light", category)
		assert_true(mixed[1] > mixed[0] * 1.5, "el pesado desplaza al ligero %s" % [mixed])
		var swapped: Array[float] = _collide("light", "heavy", category)
		assert_true(absf(swapped[0] - mixed[1]) < 0.001, "no depende del id")


func test_collision_impulse_and_plane_knock_decays() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var first: VehicleState = Helper.place(simulation, 0, 100.0, -0.6)
	var second: VehicleState = Helper.place(simulation, 1, 100.0, 0.6)
	first.linear_velocity = Vector3(30, 0, 0)
	second.linear_velocity = Vector3(-30, 0, 0)
	var events: Array[RaceEvent] = []
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world, events)
	assert_equal(Helper.count(events, RaceEvent.Type.COLLISION), 1, "evento")
	assert_true(first.knock_velocity.x < -1.0 and second.knock_velocity.x > 1.0, "empuje")
	assert_true(first.knock_velocity.length() <= simulation.config.air_tuning.max_impulse + 0.01,
			"límite")
	Helper.run(simulation, 120)
	assert_equal(first.knock_velocity, Vector3.ZERO, "decae")


func test_collision_does_not_push_into_wall() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	_fixture.add_box(Vector3(2.5, 3, -100), Vector3(1, 6, 40))
	# Contra el muro (cara en x = 2) y empujado hacia él.
	var pushed: VehicleState = Helper.place(simulation, 0, 100.0, 1.0)
	Helper.place(simulation, 1, 100.0, 0.2)
	for index: int in 30:
		simulation.state.vehicles[1].position.x = pushed.position.x - 0.5
		Helper.run(simulation, 1)
		assert_true(pushed.position.x < 1.1, "dentro del muro: %f" % pushed.position.x)


func test_respawning_vehicles_do_not_collide() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	var first: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 100.0)
	first.respawn_ticks = 50
	var at: Vector3 = first.position
	var events: Array[RaceEvent] = []
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world, events)
	assert_equal(simulation.state.vehicles[1].position, at, "no se separan")
