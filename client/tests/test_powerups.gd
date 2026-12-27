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
	assert_equal(odds.front, PackedInt32Array([25, 35, 10, 30, 0]), "1 y 2")
	assert_equal(odds.middle, PackedInt32Array([55, 15, 15, 10, 5]), "3 a 5")
	assert_equal(odds.back, PackedInt32Array([50, 5, 30, 5, 10]), "6 a 8")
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
	assert_true(target.stagger_ticks != 0 or target.immunity_ticks < Damage.IMMUNITY_TICKS
			- Stagger.TICKS, "desestabiliza")
	assert_true(simulation.state.missiles.is_empty(), "desaparece")


func _stagger_run(category: VehicleState.Category, push: Vector3) -> Dictionary:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
	var vehicle: VehicleState = Helper.place(simulation, 0, 60.0)
	var input := VehicleInput.new()
	input.throttle = 1.0
	Helper.run(simulation, 120, {0: input})
	Damage.apply_hit(simulation.state, simulation.track, vehicle, 40, -1, &"test",
			[] as Array[RaceEvent], push)
	var result: Dictionary = {swing = 0.0, roll = 0.0, final = 0.0, side = 0.0}
	for tick: int in Stagger.TICKS + 20:
		Helper.run(simulation, 1, {0: input})
		var angles: Vector3 = Basis(vehicle.rotation).get_euler()
		if absf(angles.y) > absf(result.swing):
			result.swing = angles.y
		result.roll = maxf(result.roll, absf(angles.z))
		result.final = angles.y
	result.side = vehicle.position.x
	result.ticks = vehicle.stagger_ticks
	print_verbose("%s %s" % [category, result])
	return result


func test_missile_hit_destabilizes_and_recovers() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var right: Dictionary = _stagger_run(category, Vector3(0.5, 0, -1))
		var left: Dictionary = _stagger_run(category, Vector3(-0.5, 0, -1))
		var name: String = "categoría %d" % category
		assert_true(right.swing > deg_to_rad(10.0) and right.swing < deg_to_rad(30.0),
				"%s: coletazo moderado, %.1f°" % [name, rad_to_deg(right.swing)])
		assert_true(left.swing < -deg_to_rad(10.0), name + ": hacia el lado del golpe")
		assert_true(absf(right.final) < deg_to_rad(3.0), name + ": recupera el rumbo")
		assert_equal(right.ticks, 0, name + ": termina")
		assert_true(absf(right.side) < 5.0, "%s: desvío %.1f u" % [name, right.side])
		if category == Helper.AIR:
			assert_true(right.roll > deg_to_rad(20.0), name + ": se ladea")


func test_smoke_and_burst_are_only_for_planes() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
		var vehicle: VehicleState = simulation.state.vehicles[0]
		var random := RandomNumberGenerator.new()
		random.seed = 5
		var seen: Dictionary[int, bool] = {}
		for index: int in 400:
			vehicle.inventory.clear()
			PowerupSystem.grant(simulation.state, simulation.config, vehicle, random,
					[] as Array[RaceEvent])
			seen[vehicle.inventory[0]] = true
		var air: bool = category == Helper.AIR
		assert_equal([seen.has(Helper.GLUE), seen.has(Helper.SMOKE), seen.has(Helper.BURST)],
				[not air, air, air], "categoría %d" % category)


func test_smoke_trail_slows_followers_once_per_trail() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var owner: VehicleState = Helper.place(simulation, 0, 60.0)
	var rival: VehicleState = Helper.place(simulation, 1, 35.0)
	var input := VehicleInput.new()
	input.throttle = 1.0
	var both: Dictionary = {0: input, 1: input}
	Helper.run(simulation, 60, both)
	owner.inventory = PackedInt32Array([Helper.SMOKE])
	var fast: float = rival.cruise_speed
	var press: VehicleInput = _press()
	press.throttle = 1.0
	Helper.run(simulation, 1, {0: press, 1: input})
	var events: Array[RaceEvent] = Helper.run(simulation, 60, both)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "una vez por estela")
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 0), 0, "el dueño no")
	assert_true(rival.cruise_speed < fast * 0.7, "más lento: %.1f" % rival.cruise_speed)
	assert_equal(rival.integrity, 100, "sin daño")
	events = Helper.run(simulation, 29 + 6, both)
	assert_equal(owner.smoke_ticks, 0, "deja de echar humo")
	assert_true(simulation.state.glues.size() >= 14, "estela de %d nubes"
			% simulation.state.glues.size())
	Helper.run(simulation, 240, both)
	assert_true(simulation.state.glues.is_empty(), "se disipa")


func test_burst_splits_between_the_two_nearest_planes() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 4, Helper.AIR)
	Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 125.0, 4.0)
	Helper.place(simulation, 2, 80.0, -4.0)
	Helper.place(simulation, 3, 150.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.BURST)
	var steepest: int = 0
	for tick: int in 160:
		events.append_array(Helper.run(simulation, 1))
		steepest = maxi(steepest, absi(simulation.state.vehicles[1].stagger_percent)
				if simulation.state.vehicles[1].stagger_ticks != 0 else 0)
	var hits: Array[int] = []
	for id: int in 4:
		hits.append(Helper.count(events, RaceEvent.Type.HIT, id))
	assert_true(hits[1] >= 3 and hits[2] >= 3, "impactos %s" % [hits])
	assert_equal([hits[0], hits[3]], [0, 0], "ni el dueño ni el tercero")
	assert_equal(simulation.state.vehicles[1].integrity, 100 - 3 * hits[1], "daño chico")
	assert_equal(steepest, Damage.LIGHT_STAGGER, "poca desestabilización")
	assert_true(simulation.state.missiles.is_empty(), "alcance corto")


func test_burst_reaches_a_plane_flying_away_at_120() -> void:
	for gap: float in [115.0, 125.0]:
		var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
		var shooter: VehicleState = Helper.place(simulation, 0, 40.0)
		var rival: VehicleState = Helper.place(simulation, 1, 40.0 + gap)
		# A velocidad máxima: es cuando más lejos tiene que llegar el disparo.
		for vehicle: VehicleState in [shooter, rival]:
			vehicle.cruise_speed = 60.0
			vehicle.linear_velocity = Vector3(0, 0, -60)
		var input := VehicleInput.new()
		input.throttle = 1.0
		# Recién colocados suben un instante hasta su nivel.
		Helper.run(simulation, 10, {0: input, 1: input})
		shooter.burst_ticks = 5
		var events: Array[RaceEvent] = Helper.run(simulation, 60, {0: input, 1: input})
		assert_equal(Burst.targets_for(simulation.state, shooter, 120.0).size(),
				1 if gap < 120.0 else 0, "objetivo a %.0f" % gap)
		if gap < 120.0:
			assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "impacta a %.0f" % gap)


func test_burst_reach_is_shorter_than_the_missile() -> void:
	var config: RaceConfig = Helper.RaceSetup.create(1, Helper.AIR)
	var missile: PowerupDef = config.powerups[Helper.MISSILE]
	var burst: PowerupDef = config.powerups[Helper.BURST]
	assert_true(burst.speed * burst.duration_ticks < missile.speed * missile.duration_ticks * 0.3,
			"alcance")


func test_absorbed_hit_does_not_destabilize() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.bubble_ticks = 100
	Damage.apply_hit(simulation.state, simulation.track, vehicle, 40, -1, &"test",
			[] as Array[RaceEvent], Vector3.FORWARD)
	assert_equal(vehicle.stagger_ticks, 0, "la burbuja lo evita")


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
		rival.linear_velocity = Vector3(0, 0, -58)
		rival.cruise_speed = 58.0 if category == Helper.AIR else 0.0
		var events: Array[RaceEvent] = Helper.run(simulation, 1)
		assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "pega")
		assert_equal(rival.slow_ticks, 120, "duración")
		assert_true(rival.linear_velocity.length() < 58.0 * 0.6 + 0.5, "más lento")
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
	# Separados: el giro de un golpe de ala podría volver a juntarlos.
	second.position.z += 40.0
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


func _use_back(simulation: RaceSimulation, id: int, powerup: int) -> Array[RaceEvent]:
	simulation.state.vehicles[id].inventory = PackedInt32Array([powerup])
	var input: VehicleInput = _press()
	input.aim_back = true
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {id: input})
	events.append_array(Helper.run(simulation, 1))
	return events


# Rampa que sube hacia -Z desde el suelo en z = foot.
func _add_ramp(foot: float, degrees: float, length: float = 20.0) -> void:
	var angle: float = deg_to_rad(degrees)
	var body := StaticBody3D.new()
	var basis := Basis(Vector3.RIGHT, angle)
	body.transform = Transform3D(basis, Vector3(0, 0, foot)
			+ basis * Vector3(0, -0.5, -length * 0.5))
	body.set_meta(SimWorld.SURFACE_META, Fixture.HARD)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12, 1, length)
	collision.shape = shape
	body.add_child(collision)
	_fixture.root.add_child(body)


func test_missile_backwards_chases_the_rival_behind() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	Helper.place(simulation, 0, 200.0)
	var target: VehicleState = Helper.place(simulation, 1, 140.0, 3.0)
	Helper.place(simulation, 2, 300.0)
	Helper.run(simulation, 1)
	var events: Array[RaceEvent] = _use_back(simulation, 0, Helper.MISSILE)
	assert_equal(events[1].other_id, 1, "objetivo de atrás")
	assert_true(simulation.state.missiles[0].direction.z > 0.8, "sale hacia atrás")
	events = Helper.run(simulation, 90)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "impacta")
	assert_equal(target.integrity, 60, "40 de daño")


func test_missile_backwards_without_target_follows_track() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 250.0)
	_use_back(simulation, 0, Helper.MISSILE)
	Helper.run(simulation, 60)
	var missile: MissileState = simulation.state.missiles[0]
	assert_equal(missile.target_id, -1, "sin objetivo")
	assert_true(missile.backward and missile.position.z > -130.0 and absf(missile.position.x) < 0.5,
			"recorre la curva al revés %s" % missile.position)
	var events: Array[RaceEvent] = Helper.run(simulation, 260)
	assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DESTROYED), 1, "se agota")


func test_band_hits_ahead_or_behind() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		for back: bool in [false, true]:
			var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
			Helper.place(simulation, 0, 150.0)
			var target: VehicleState = Helper.place(simulation, 1, 110.0 if back else 190.0)
			# El avión recién colocado cabecea un instante hasta nivelarse.
			if category == Helper.AIR:
				Helper.run(simulation, 60)
			var events: Array[RaceEvent] = _use_back(simulation, 0, Helper.BAND) if back \
					else _use(simulation, 0, Helper.BAND)
			assert_equal(events[1].other_id, -1, "sin objetivo")
			events = Helper.run(simulation, 40)
			var name: String = "categoría %d atrás %s" % [category, back]
			assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, name + ": impacta")
			assert_equal(target.integrity, 70, name + ": 30 de daño")


func test_band_bounces_and_breaks() -> void:
	_fixture.add_box(Vector3(0, 6, -130), Vector3(30, 14, 1))
	_fixture.add_box(Vector3(0, 6, -70), Vector3(30, 14, 1))
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		for bounces: int in [1, 2, 3]:
			var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
			var def: PowerupDef = simulation.config.powerups[Helper.BAND].duplicate()
			def.bounces = bounces
			simulation.config.powerups[Helper.BAND] = def
			Helper.place(simulation, 0, 100.0)
			var events: Array[RaceEvent] = _use(simulation, 0, Helper.BAND)
			events.append_array(Helper.run(simulation, 200))
			var name: String = "categoría %d, %d rebotes" % [category, bounces]
			assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_BOUNCED), bounces, name)
			assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DESTROYED), 1,
					name + ": se rompe")
			assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, name + ": nunca al dueño")


func test_band_reflects_off_an_angled_wall() -> void:
	_fixture.add_box(Vector3(0, 3, -130), Vector3(20, 8, 1), deg_to_rad(45.0))
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 100.0)
	_use(simulation, 0, Helper.BAND)
	Helper.run(simulation, 30)
	var band: MissileState = simulation.state.missiles[0]
	assert_true(absf(band.direction.x) > 0.95 and absf(band.direction.y) < 0.001,
			"dirección %s" % band.direction)


func test_band_climbs_a_ramp_without_bouncing() -> void:
	_add_ramp(-130.0, 20.0, 40.0)
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 100.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.BAND)
	events.append_array(Helper.run(simulation, 28))
	assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_BOUNCED), 0, "sin rebotes")
	assert_true(simulation.state.missiles.size() == 1
			and simulation.state.missiles[0].position.y > 5.0, "sube la rampa")


func test_magnet_deflects_missile_and_band() -> void:
	for powerup: int in [Helper.MISSILE, Helper.BAND]:
		var simulation: RaceSimulation = Helper.create(_fixture, 2)
		var owner: VehicleState = Helper.place(simulation, 0, 100.0)
		var holder: VehicleState = Helper.place(simulation, 1, 160.0)
		Helper.run(simulation, 1)
		_use(simulation, 1, Helper.MAGNET)
		var events: Array[RaceEvent] = _use(simulation, 0, powerup)
		events.append_array(Helper.run(simulation, 40))
		assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DEFLECTED, 1), 1, "desvía")
		assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, "sin impactos %d" % powerup)
		assert_equal([holder.integrity, owner.integrity], [100, 100], "enteros")
		assert_true(holder.magnet_ticks > 0, "no se gasta")
		var missile: MissileState = simulation.state.missiles[0]
		assert_true(missile.deflected and missile.target_id == -1 and missile.direction.z > 0.9,
				"vuelve recto %s" % missile.direction)
		Helper.run(simulation, 180)
		assert_equal(holder.magnet_ticks, 0, "dura 3 s")


func test_deflected_missile_can_hit_a_third() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	Helper.place(simulation, 0, 60.0)
	Helper.place(simulation, 1, 160.0)
	var third: VehicleState = Helper.place(simulation, 2, 120.0)
	Helper.run(simulation, 1)
	_use(simulation, 1, Helper.MAGNET)
	# Sale ya pasado el tercero, que solo lo recibe a la vuelta.
	var events: Array[RaceEvent] = []
	Missiles.launch(simulation.state, simulation.config, simulation.track,
			simulation.state.vehicles[0], Helper.MISSILE, events)
	simulation.state.missiles[0].position = Vector3(0, 1.15, -130)
	simulation.state.missiles[0].track_offset = 130.0
	events = Helper.run(simulation, 60)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 2), 1, "golpea a otro")
	assert_equal(third.integrity, 60, "40 de daño")


func test_magnet_deflects_burst() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	Helper.place(simulation, 0, 100.0)
	var holder: VehicleState = Helper.place(simulation, 1, 130.0)
	holder.magnet_ticks = 10000
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.BURST)
	events.append_array(Helper.run(simulation, 160))
	assert_true(Helper.count(events, RaceEvent.Type.MISSILE_DEFLECTED, 1) > 3, "desvía")
	assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, "sin impactos")


func test_spring_jumps_about_six_units_and_keeps_speed() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
	var input := VehicleInput.new()
	input.throttle = 1.0
	Helper.run(simulation, 120, {0: input})
	var rest: float = vehicle.position.y
	var speed: float = -vehicle.linear_velocity.z
	vehicle.inventory = PackedInt32Array([Helper.SPRING])
	var press: VehicleInput = _press()
	press.throttle = 1.0
	Helper.run(simulation, 1, {0: press})
	var top: float = rest
	for tick: int in 90:
		Helper.run(simulation, 1, {0: input})
		top = maxf(top, vehicle.position.y)
	assert_true(top - rest > 4.5 and top - rest < 7.5, "altura %.2f" % (top - rest))
	assert_true(-vehicle.linear_velocity.z >= speed - 0.5, "conserva la marcha")
	assert_true(absf(vehicle.position.y - rest) < 0.4, "vuelve al suelo")


func test_spring_raises_plane_one_level() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	var vehicle: VehicleState = Helper.place(simulation, 0, 40.0)
	Helper.run(simulation, 30)
	var height: float = vehicle.position.y
	_use(simulation, 0, Helper.SPRING)
	assert_equal(vehicle.flight_level, 1, "sube un nivel")
	Helper.run(simulation, 20)
	assert_true(vehicle.position.y > height + 4.0, "ascenso rápido %.1f" % (vehicle.position.y - height))
	for index: int in 3:
		_use(simulation, 0, Helper.SPRING)
	assert_equal(vehicle.flight_level, 2, "tope")


func test_spring_dodges_a_missile() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 60.0)
	var target: VehicleState = Helper.place(simulation, 1, 160.0)
	Helper.run(simulation, 1)
	_use(simulation, 0, Helper.MISSILE)
	target.inventory = PackedInt32Array([Helper.SPRING])
	while simulation.state.missiles[0].position.distance_to(target.position) > 30.0:
		Helper.run(simulation, 1)
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {1: _press()})
	assert_true(simulation.state.missiles[0].deflected, "pierde el objetivo")
	events.append_array(Helper.run(simulation, 60))
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 0, "lo esquiva")


func test_marbles_spread_and_hit_once_per_handful() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 100.0)
	var rival: VehicleState = Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.MARBLES)
	var glues: Array[GluePatch] = simulation.state.glues
	assert_equal(glues.size(), 6, "seis canicas")
	for patch: GluePatch in glues:
		assert_true(patch.position.z > -96.0 and absf(patch.position.x) <= 5.1
				and absf(patch.position.y - 1.15) < 0.01, "detrás %s" % patch.position)
	# Entre dos canicas: toca ambas a la vez.
	rival = Helper.place(simulation, 1, 93.5, 0.0)
	rival.linear_velocity = Vector3(0, 0, -30)
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "un golpe")
	assert_true(rival.stagger_ticks != 0 and rival.stagger_percent == 100, "desestabiliza")
	assert_equal(rival.integrity, 100, "sin daño")
	assert_equal([rival.slow_ticks, rival.immunity_ticks], [0, 0], "no frena")
	for patch: GluePatch in simulation.state.glues:
		assert_true(patch.affected & 2 != 0, "todo el puñado")
	Helper.run(simulation, 60)
	rival = Helper.place(simulation, 1, 95.0, 1.0)
	events = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, "una sola vez")
	Helper.run(simulation, 720)
	assert_true(simulation.state.glues.is_empty(), "desaparecen")


func test_marbles_respect_bubble_stagger_and_limit() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var owner: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.MARBLES)
	var patch: GluePatch = simulation.state.glues[0]
	assert_true(absf(patch.position.y - owner.position.y) < 0.5, "suspendidas")
	var rival: VehicleState = simulation.state.vehicles[1]
	rival.position = patch.position
	rival.stagger_ticks = 10
	Glue.step(simulation.state, simulation.config, [] as Array[RaceEvent])
	assert_equal(patch.affected, 0, "desestabilizado: no lo marca")
	rival.stagger_ticks = 0
	rival.bubble_ticks = 100
	var events: Array[RaceEvent] = []
	Glue.step(simulation.state, simulation.config, events)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED, 1), 1, "absorbe")
	assert_equal([rival.stagger_ticks, rival.bubble_ticks], [0, 0], "sin efecto")
	for index: int in 12:
		Marbles.drop(simulation.state, simulation.config, simulation.world, owner,
				Helper.MARBLES)
	assert_equal(simulation.state.glues.size(), Glue.MAX_PATCHES, "tope")


func test_kitchen_timer_slows_only_those_ahead() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	var user: VehicleState = Helper.place(simulation, 0, 100.0)
	var ahead: VehicleState = Helper.place(simulation, 1, 160.0)
	var behind: VehicleState = Helper.place(simulation, 2, 60.0)
	Helper.run(simulation, 1)
	ahead.linear_velocity = Vector3(0, 0, -50)
	ahead.inventory.clear()
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.TIMER)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "al de adelante")
	assert_equal(Helper.count(events, RaceEvent.Type.HIT), 1, "solo a él")
	assert_equal([user.slow_ticks, behind.slow_ticks], [0, 0], "ni él ni los de atrás")
	assert_equal(ahead.slow_factor, 0.8, "un 20 %")
	assert_true(ahead.slow_ticks > 170, "3 s")
	assert_true(-ahead.linear_velocity.z > 48.0, "sin recorte de golpe")
	# El pegamento reduce más: queda el factor más fuerte.
	var speed: float = ahead.linear_velocity.length()
	Glue._stick(simulation.state, ahead, 0, simulation.config.powerups[Helper.GLUE], events)
	assert_equal(ahead.slow_factor, 0.6, "pegamento")
	assert_true(ahead.linear_velocity.length() < speed * 0.6 + 0.01, "recorta")
	_use(simulation, 0, Helper.TIMER)
	assert_equal(ahead.slow_factor, 0.6, "no lo reemplaza")
	ahead.bubble_ticks = 100
	events = _use(simulation, 0, Helper.TIMER)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED, 1), 1, "burbuja")


# La predicción usa los mismos usos con los rivales reales: no puede tocarlos.
func test_kitchen_timer_is_not_applied_by_use() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	var user: VehicleState = Helper.place(simulation, 0, 60.0)
	var ahead: VehicleState = Helper.place(simulation, 1, 160.0)
	Helper.run(simulation, 1)
	user.inventory = PackedInt32Array([Helper.TIMER])
	PowerupSystem.use(simulation.state, simulation.config, simulation.track, simulation.world,
			user, _press(), [] as Array[RaceEvent])
	assert_equal(ahead.slow_ticks, 0, "sin efecto")


func _shove(giant: bool) -> float:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	var first: VehicleState = Helper.place(simulation, 0, 100.0, -0.8)
	var second: VehicleState = Helper.place(simulation, 1, 100.0, 0.8)
	simulation.config.participants[1].stats = simulation.config.participants[0].stats
	first.linear_velocity = Vector3(10, 0, 0)
	first.giant_ticks = 100 if giant else 0
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world,
			[] as Array[RaceEvent])
	return second.linear_velocity.x


func test_giant_pushes_harder() -> void:
	var normal: float = _shove(false)
	var giant: float = _shove(true)
	assert_true(giant > normal * 1.3, "%.1f frente a %.1f" % [giant, normal])


func test_giant_does_not_fit_a_narrow_gap() -> void:
	_fixture.add_box(Vector3(-6.5, 3, -100), Vector3(10, 6, 2))
	_fixture.add_box(Vector3(6.5, 3, -100), Vector3(10, 6, 2))
	var input := VehicleInput.new()
	input.throttle = 1.0
	for giant: bool in [false, true]:
		var simulation: RaceSimulation = Helper.create(_fixture)
		var vehicle: VehicleState = Helper.place(simulation, 0, 70.0)
		vehicle.giant_ticks = 100000 if giant else 0
		Helper.run(simulation, 120, {0: input})
		assert_equal(vehicle.position.z < -110.0, not giant,
				"gigante %s en z %.1f" % [giant, vehicle.position.z])


func test_giant_drives_like_a_normal_car_and_climbs_ramps() -> void:
	var input := VehicleInput.new()
	input.throttle = 1.0
	for ramp: bool in [false, true]:
		if ramp:
			_add_ramp(-80.0, 18.0, 30.0)
		var ends: Array[Vector3] = []
		var top: Array[float] = []
		for giant: bool in [false, true]:
			var simulation: RaceSimulation = Helper.create(_fixture)
			var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
			Helper.run(simulation, 30)
			vehicle.giant_ticks = 100000 if giant else 0
			var highest: float = 0.0
			for tick: int in 150:
				Helper.run(simulation, 1, {0: input})
				highest = maxf(highest, vehicle.position.y)
			ends.append(vehicle.position)
			top.append(highest)
		assert_true(ends[0].distance_to(ends[1]) < (2.0 if ramp else 0.01),
				"rampa %s: %s y %s" % [ramp, ends[0], ends[1]])
		if ramp:
			assert_true(top[1] > 5.0, "sube %.1f" % top[1])


func test_giant_next_to_a_wall_is_neither_thrown_nor_sunk() -> void:
	_fixture.add_box(Vector3(2.5, 3, -100), Vector3(1, 6, 40))
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 100.0, 1.0)
	_use(simulation, 0, Helper.GIANT)
	assert_true(vehicle.giant_ticks > 350, "6 s")
	Helper.run(simulation, 30)
	assert_true(vehicle.position.x > -0.3 and vehicle.position.x < 0.15,
			"apartado justo lo necesario: %f" % vehicle.position.x)
	assert_true(absf(vehicle.position.y - 1.15) < 0.1, "altura %f" % vehicle.position.y)
	assert_true(vehicle.linear_velocity.length() < 0.5, "quieto")
	Helper.run(simulation, 360)
	assert_equal([vehicle.giant_ticks, vehicle.size()], [0, 1.0], "termina")


func test_magnet_and_giant_end_with_respawn() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.magnet_ticks = 100
	vehicle.giant_ticks = 100
	Respawn.begin(vehicle, VehicleState.RespawnCause.MANUAL, simulation.track)
	assert_equal([vehicle.magnet_ticks, vehicle.giant_ticks], [0, 0], "reaparición")


func test_new_effects_are_deterministic() -> void:
	var digests: Array[String] = []
	for index: int in 2:
		var simulation: RaceSimulation = Helper.create(_fixture, 3)
		Helper.place(simulation, 0, 100.0)
		Helper.place(simulation, 1, 80.0)
		Helper.place(simulation, 2, 140.0)
		for powerup: int in [Helper.BAND, Helper.MARBLES, Helper.GIANT, Helper.TIMER,
				Helper.MAGNET, Helper.SPRING]:
			_use(simulation, 0, powerup)
			Helper.run(simulation, 10)
		digests.append(simulation.state.digest())
	assert_equal(digests[1], digests[0], "igual")
