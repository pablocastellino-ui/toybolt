extends "res://tests/base_test.gd"
## Cápsulas, inventario, probabilidades y efectos de las armas.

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
	vehicle.inventory = PackedInt32Array([Helper.ARMOR, Helper.ROCKET])
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.CAPSULE_COLLECTED), 1, "se consume")
	assert_equal(Helper.count(events, RaceEvent.Type.POWERUP_GRANTED), 0, "no otorga")
	assert_equal(vehicle.inventory, PackedInt32Array([Helper.ARMOR, Helper.ROCKET]), "igual")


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
	vehicle.inventory = PackedInt32Array([Helper.ARMOR, Helper.ROCKET])
	var events: Array[RaceEvent] = Helper.run(simulation, 10, {0: _press()})
	assert_equal(Helper.count(events, RaceEvent.Type.POWERUP_USED), 1, "una vez")
	assert_equal(vehicle.inventory, PackedInt32Array([Helper.ROCKET]), "usa el más antiguo")
	assert_true(vehicle.armor_ticks > 0, "blindaje activo")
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


func test_armor_absorbs_one_hit() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	_use(simulation, 0, Helper.ARMOR)
	var events: Array[RaceEvent] = _hit(simulation, 0, 40)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED), 1, "absorbe")
	assert_equal(vehicle.integrity, 100, "sin daño")
	assert_equal(vehicle.armor_ticks, 0, "desaparece")
	_use(simulation, 0, Helper.ARMOR)
	Helper.run(simulation, 300)
	assert_equal(vehicle.armor_ticks, 0, "vence a los 300 pasos")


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
	# Ancho de las pistas reales: a la velocidad de un avión, el borde no debe intervenir.
	_fixture.track.corridor_half_width = 28.0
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
		var allowed: float = 5.0 * Helper.RaceSetup.create(1, category).tuning_for(category).speed_scale
		assert_true(absf(right.side) < allowed, "%s: desvío %.1f u" % [name, right.side])
		if category == Helper.AIR:
			assert_true(right.roll > deg_to_rad(20.0), name + ": se ladea")


func test_smoke_is_only_for_planes_and_napalm_for_cars() -> void:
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
		assert_equal([seen.has(Helper.NAPALM), seen.has(Helper.SMOKE), seen.has(Helper.GUN),
				seen.has(Helper.CANNON)], [not air, air, true, true], "categoría %d" % category)


func test_smoke_screen_slows_followers_once_per_trail() -> void:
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
	assert_true(simulation.state.hazards.size() >= 14, "estela de %d nubes"
			% simulation.state.hazards.size())
	Helper.run(simulation, 240, both)
	assert_true(simulation.state.hazards.is_empty(), "se disipa")


func test_gun_splits_between_the_two_nearest_planes() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 4, Helper.AIR)
	Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 125.0, 4.0)
	Helper.place(simulation, 2, 80.0, -4.0)
	Helper.place(simulation, 3, 150.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.GUN)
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


func test_gun_reaches_a_plane_flying_away_at_120() -> void:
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
		shooter.gun_ticks = 5
		var events: Array[RaceEvent] = Helper.run(simulation, 60, {0: input, 1: input})
		assert_equal(MachineGun.targets_for(simulation.state, shooter, 120.0).size(),
				1 if gap < 120.0 else 0, "objetivo a %.0f" % gap)
		if gap < 120.0:
			assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "impacta a %.0f" % gap)


func test_gun_reach_is_shorter_than_the_missile() -> void:
	var config: RaceConfig = Helper.RaceSetup.create(1, Helper.AIR)
	var missile: PowerupDef = config.powerups[Helper.MISSILE]
	var gun: PowerupDef = config.powerups[Helper.GUN]
	assert_true(gun.speed * gun.duration_ticks < missile.speed * missile.duration_ticks * 0.3,
			"alcance")


func test_absorbed_hit_does_not_destabilize() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.armor_ticks = 100
	Damage.apply_hit(simulation.state, simulation.track, vehicle, 40, -1, &"test",
			[] as Array[RaceEvent], Vector3.FORWARD)
	assert_equal(vehicle.stagger_ticks, 0, "el blindaje lo evita")


func test_missile_without_target_follows_track_and_expires() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 100.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.MISSILE)
	assert_equal(events[1].other_id, -1, "sin objetivo")
	Helper.run(simulation, 60)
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


func test_rocket_booster_accelerates_car_and_plane() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var simulation: RaceSimulation = Helper.create(_fixture, 1, category)
		var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
		var forward := VehicleInput.new()
		forward.throttle = 1.0
		Helper.run(simulation, 300, {0: forward})
		var normal: float = vehicle.linear_velocity.length()
		_use(simulation, 0, Helper.ROCKET)
		Helper.run(simulation, 60, {0: forward})
		assert_true(vehicle.linear_velocity.length() > normal + 4.0,
				"turbo en %d: %f a %f" % [category, normal, vehicle.linear_velocity.length()])
		Helper.run(simulation, 200, {0: forward})
		assert_true(vehicle.linear_velocity.length() < normal + 0.5, "vuelve a la máxima")


func test_hazard_slows_rival_but_not_owner_at_first() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
		var owner: VehicleState = Helper.place(simulation, 0, 100.0)
		var rival: VehicleState = Helper.place(simulation, 1, 40.0)
		_use(simulation, 0, Helper.NAPALM)
		var patch: HazardPatch = simulation.state.hazards[0]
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
		assert_true(simulation.state.hazards.is_empty(), "permanece 900 pasos")


func test_armor_absorbs_napalm() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.NAPALM)
	var rival: VehicleState = Helper.place(simulation, 1, -simulation.state.hazards[0].position.z)
	rival.armor_ticks = 100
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


func test_cannon_hits_ahead_or_behind() -> void:
	for category: VehicleState.Category in [Helper.GROUND, Helper.AIR]:
		for back: bool in [false, true]:
			var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
			Helper.place(simulation, 0, 150.0)
			# En el aire el obús cae desde la altura del avión: llega menos lejos.
			var gap: float = 40.0 if category == Helper.GROUND else 25.0
			var target: VehicleState = Helper.place(simulation, 1, 150.0 - gap if back else 150.0 + gap)
			# El avión recién colocado cabecea un instante hasta nivelarse.
			if category == Helper.AIR:
				Helper.run(simulation, 60)
			var events: Array[RaceEvent] = _use_back(simulation, 0, Helper.CANNON) if back \
					else _use(simulation, 0, Helper.CANNON)
			assert_equal(events[1].other_id, -1, "sin objetivo")
			events = Helper.run(simulation, 40)
			var name: String = "categoría %d atrás %s" % [category, back]
			assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, name + ": un golpe")
			assert_equal(target.integrity, 65, name + ": 35 de daño, sin contar dos veces")
			assert_equal(Helper.count(events, RaceEvent.Type.EXPLOSION), 1, name + ": explota")


func test_cannon_flies_an_arc_and_explodes_on_the_ground() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	Helper.place(simulation, 0, 50.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.CANNON)
	var highest: float = 0.0
	while not simulation.state.missiles.is_empty():
		highest = maxf(highest, simulation.state.missiles[0].position.y)
		events.append_array(Helper.run(simulation, 1))
	assert_true(highest > 2.3 and highest < 4.0, "arco %.2f" % highest)
	var blasts: Array = events.filter(func(event: RaceEvent) -> bool:
		return event.type == RaceEvent.Type.EXPLOSION)
	assert_equal(blasts.size(), 1, "una explosión")
	var at: Vector3 = blasts[0].position
	var reach: float = -50.0 - at.z
	assert_true(reach > 60.0 and reach < 90.0 and at.y < 0.8, "cae a %.1f u, altura %.2f"
			% [reach, at.y])


func test_cannon_splash_damages_neighbours() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	Helper.place(simulation, 0, 100.0)
	var struck: VehicleState = Helper.place(simulation, 1, 140.0)
	var near: VehicleState = Helper.place(simulation, 2, 140.0, 4.0)
	_use(simulation, 0, Helper.CANNON)
	Helper.run(simulation, 40)
	assert_equal(struck.integrity, 65, "impacto directo")
	assert_true(near.integrity < 90 and near.integrity > 75, "onda: %d" % near.integrity)


func test_explosion_falls_off_and_spares_owner_and_cover() -> void:
	_fixture.add_box(Vector3(0, 3, -106), Vector3(20, 8, 1))
	var simulation: RaceSimulation = Helper.create(_fixture, 5)
	var owner: VehicleState = Helper.place(simulation, 0, 100.0)
	var close: VehicleState = Helper.place(simulation, 1, 100.0, 1.0)
	var edge: VehicleState = Helper.place(simulation, 2, 94.0)
	var covered: VehicleState = Helper.place(simulation, 3, 108.0)
	var far: VehicleState = Helper.place(simulation, 4, 80.0)
	var events: Array[RaceEvent] = []
	Damage.explode(simulation.state, simulation.track, simulation.world,
			Vector3(0, 1.15, -100), 10.0, 30, 0, &"mines", events)
	assert_equal(Helper.count(events, RaceEvent.Type.EXPLOSION), 1, "un hecho")
	assert_equal([owner.integrity, covered.integrity, far.integrity], [100, 100, 100],
			"dueño, cubierto y lejano")
	assert_equal(close.integrity, 100 - roundi(30.0 * lerpf(1.0, 0.4, 0.1)), "cerca")
	assert_equal(edge.integrity, 100 - roundi(30.0 * lerpf(1.0, 0.4, 0.6)), "lejos")
	assert_true(close.stagger_ticks != 0, "desestabiliza")


func test_machine_gun_hits_cars() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 100.0)
	var rival: VehicleState = Helper.place(simulation, 1, 160.0, 3.0)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.GUN)
	events.append_array(Helper.run(simulation, 160))
	assert_true(Helper.count(events, RaceEvent.Type.HIT, 1) >= 18, "impactos %d"
			% Helper.count(events, RaceEvent.Type.HIT, 1))
	assert_true(rival.integrity <= 46, "daño %d" % rival.integrity)


func test_flares_deflect_missile_and_shell() -> void:
	for powerup: int in [Helper.MISSILE, Helper.CANNON]:
		var simulation: RaceSimulation = Helper.create(_fixture, 2)
		var owner: VehicleState = Helper.place(simulation, 0, 100.0)
		var holder: VehicleState = Helper.place(simulation, 1, 160.0)
		Helper.run(simulation, 1)
		_use(simulation, 1, Helper.FLARES)
		var events: Array[RaceEvent] = _use(simulation, 0, powerup)
		events.append_array(Helper.run(simulation, 40))
		assert_equal(Helper.count(events, RaceEvent.Type.MISSILE_DEFLECTED, 1), 1, "desvía")
		assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, "sin impactos %d" % powerup)
		assert_equal([holder.integrity, owner.integrity], [100, 100], "enteros")
		assert_true(holder.flare_ticks > 0, "no se gasta")
		var missile: MissileState = simulation.state.missiles[0]
		assert_true(missile.deflected and missile.target_id == -1 and missile.direction.z > 0.9,
				"vuelve recto %s" % missile.direction)
		Helper.run(simulation, 180)
		assert_equal(holder.flare_ticks, 0, "dura 3 s")


func test_deflected_missile_can_hit_a_third() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	Helper.place(simulation, 0, 60.0)
	Helper.place(simulation, 1, 160.0)
	var third: VehicleState = Helper.place(simulation, 2, 120.0)
	Helper.run(simulation, 1)
	_use(simulation, 1, Helper.FLARES)
	# Sale ya pasado el tercero, que solo lo recibe a la vuelta.
	var events: Array[RaceEvent] = []
	Missiles.launch(simulation.state, simulation.config, simulation.track,
			simulation.state.vehicles[0], Helper.MISSILE, events)
	simulation.state.missiles[0].position = Vector3(0, 1.15, -130)
	simulation.state.missiles[0].track_offset = 130.0
	events = Helper.run(simulation, 60)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 2), 1, "golpea a otro")
	assert_equal(third.integrity, 60, "40 de daño")


func test_flares_deflect_gun() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	Helper.place(simulation, 0, 100.0)
	var holder: VehicleState = Helper.place(simulation, 1, 130.0)
	holder.flare_ticks = 10000
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.GUN)
	events.append_array(Helper.run(simulation, 160))
	assert_true(Helper.count(events, RaceEvent.Type.MISSILE_DEFLECTED, 1) > 3, "desvía")
	assert_equal(Helper.count(events, RaceEvent.Type.HIT), 0, "sin impactos")


func test_jump_jet_jumps_about_six_units_and_keeps_speed() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
	var input := VehicleInput.new()
	input.throttle = 1.0
	Helper.run(simulation, 120, {0: input})
	var rest: float = vehicle.position.y
	var speed: float = -vehicle.linear_velocity.z
	vehicle.inventory = PackedInt32Array([Helper.JUMP])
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


func test_jump_jet_raises_plane_eight_units() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	var vehicle: VehicleState = Helper.place(simulation, 0, 40.0)
	Helper.run(simulation, 30)
	var height: float = vehicle.position.y
	var wanted: float = vehicle.flight_height
	_use(simulation, 0, Helper.JUMP)
	assert_equal(vehicle.flight_height, wanted + JumpJet.AIR_RISE, "sube 8 u")
	Helper.run(simulation, 20)
	assert_true(vehicle.position.y > height + 4.0, "ascenso rápido %.1f" % (vehicle.position.y - height))
	for index: int in 3:
		_use(simulation, 0, Helper.JUMP)
	assert_equal(vehicle.flight_height, simulation.config.air_tuning.max_height, "tope")


func test_jump_jet_dodges_a_missile() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 60.0)
	var target: VehicleState = Helper.place(simulation, 1, 160.0)
	Helper.run(simulation, 1)
	_use(simulation, 0, Helper.MISSILE)
	target.inventory = PackedInt32Array([Helper.JUMP])
	while simulation.state.missiles[0].position.distance_to(target.position) > 30.0:
		Helper.run(simulation, 1)
	var events: Array[RaceEvent] = Helper.run(simulation, 1, {1: _press()})
	assert_true(simulation.state.missiles[0].deflected, "pierde el objetivo")
	events.append_array(Helper.run(simulation, 60))
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 0, "lo esquiva")


func test_mines_spare_the_owner_and_explode_near_rivals() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	var owner: VehicleState = Helper.place(simulation, 0, 100.0)
	var rival: VehicleState = Helper.place(simulation, 1, 40.0)
	Helper.place(simulation, 2, 20.0)
	_use(simulation, 0, Helper.MINES)
	var hazards: Array[HazardPatch] = simulation.state.hazards
	assert_equal(hazards.size(), 4, "cuatro minas")
	for patch: HazardPatch in hazards:
		assert_true(patch.position.z > -96.0 and absf(patch.position.x) <= 4.6
				and absf(patch.position.y - 1.15) < 0.01, "detrás %s" % patch.position)
	var mine: Vector3 = hazards[0].position
	owner.position = mine
	Helper.run(simulation, 1)
	assert_equal(simulation.state.hazards.size(), 4, "al dueño no lo detecta al principio")
	owner = Helper.place(simulation, 0, 100.0)
	rival = Helper.place(simulation, 1, -mine.z, mine.x)
	rival.integrity = 10
	var events: Array[RaceEvent] = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.EXPLOSION, 0), 1, "explota")
	assert_equal(simulation.state.hazards.size(), 3, "desaparece solo esa")
	var wrecks: Array = events.filter(func(event: RaceEvent) -> bool:
		return event.type == RaceEvent.Type.WRECKED)
	assert_equal(wrecks.size(), 1, "lo desarma")
	assert_equal([wrecks[0].vehicle_id, wrecks[0].other_id], [1, 0], "atribuido al dueño")
	assert_equal(owner.integrity, 100, "el dueño intacto")
	Helper.run(simulation, 1200)
	assert_true(simulation.state.hazards.is_empty(), "duran 20 s")


func test_mine_blast_damage_and_prediction_does_not_explode() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var owner: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.MINES)
	var patch: HazardPatch = simulation.state.hazards[0]
	assert_true(absf(patch.position.y - owner.position.y) < 0.5, "suspendidas")
	var rival: VehicleState = simulation.state.vehicles[1]
	rival.position = patch.position
	rival.immunity_ticks = 0
	# Sin pista ni mundo (predicción del cliente) no explota.
	var events: Array[RaceEvent] = []
	Hazards.step(simulation.state, simulation.config, events)
	assert_equal(simulation.state.hazards.size(), 4, "sigue ahí")
	Hazards.step(simulation.state, simulation.config, events, simulation.track, simulation.world)
	assert_equal(rival.integrity, 70, "30 de daño en el centro")
	assert_true(rival.stagger_ticks != 0, "desestabiliza")
	for index: int in 20:
		Mines.drop(simulation.state, simulation.config, simulation.world, owner, Helper.MINES)
	assert_equal(simulation.state.hazards.size(), Hazards.MAX_PATCHES, "tope")


func test_napalm_damages_once_per_patch() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 100.0)
	Helper.place(simulation, 1, 40.0)
	_use(simulation, 0, Helper.NAPALM)
	var rival: VehicleState = Helper.place(simulation, 1, -simulation.state.hazards[0].position.z)
	var events: Array[RaceEvent] = Helper.run(simulation, 30)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "una vez")
	assert_equal(rival.integrity, 90, "10 de daño")
	assert_equal(rival.immunity_ticks, 0, "no da inmunidad")
	simulation.state.hazards[0].affected = 0
	rival.immunity_ticks = 60
	Helper.run(simulation, 1)
	assert_equal(rival.integrity, 90, "la inmunidad lo evita")
	assert_true(rival.slow_ticks > 100, "frena igual")
	simulation.state.hazards[0].affected = 0
	rival.immunity_ticks = 0
	rival.integrity = 5
	events = Helper.run(simulation, 1)
	assert_equal(Helper.count(events, RaceEvent.Type.WRECKED, 1), 1, "desarma")


func test_emp_slows_only_those_ahead() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 3)
	var user: VehicleState = Helper.place(simulation, 0, 100.0)
	var ahead: VehicleState = Helper.place(simulation, 1, 160.0)
	var behind: VehicleState = Helper.place(simulation, 2, 60.0)
	Helper.run(simulation, 1)
	ahead.linear_velocity = Vector3(0, 0, -50)
	ahead.inventory.clear()
	assert_equal(Emp.targets(simulation.state, user), [ahead] as Array[VehicleState], "blancos")
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.EMP)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT, 1), 1, "al de adelante")
	assert_equal(Helper.count(events, RaceEvent.Type.HIT), 1, "solo a él")
	assert_equal([user.slow_ticks, behind.slow_ticks], [0, 0], "ni él ni los de atrás")
	assert_equal(ahead.slow_factor, 0.8, "un 20 %")
	assert_true(ahead.slow_ticks > 170, "3 s")
	assert_true(-ahead.linear_velocity.z > 48.0, "sin recorte de golpe")
	# El napalm reduce más: queda el factor más fuerte.
	var speed: float = ahead.linear_velocity.length()
	Hazards._slow(simulation.state, ahead, 0, simulation.config.powerups[Helper.NAPALM], events,
			null)
	assert_equal(ahead.slow_factor, 0.6, "napalm")
	assert_true(ahead.linear_velocity.length() < speed * 0.6 + 0.01, "recorta")
	_use(simulation, 0, Helper.EMP)
	assert_equal(ahead.slow_factor, 0.6, "no lo reemplaza")
	ahead.armor_ticks = 100
	events = _use(simulation, 0, Helper.EMP)
	assert_equal(Helper.count(events, RaceEvent.Type.HIT_ABSORBED, 1), 1, "blindaje")


# La predicción usa los mismos usos con los rivales reales: no puede tocarlos ni crear bombas.
func test_emp_and_airstrike_are_not_applied_by_use() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	var user: VehicleState = Helper.place(simulation, 0, 60.0)
	var ahead: VehicleState = Helper.place(simulation, 1, 160.0)
	Helper.run(simulation, 1)
	for powerup: int in [Helper.EMP, Helper.AIRSTRIKE]:
		user.inventory = PackedInt32Array([powerup])
		user.use_held = false
		PowerupSystem.use(simulation.state, simulation.config, simulation.track, simulation.world,
				user, _press(), [] as Array[RaceEvent])
	assert_equal(ahead.slow_ticks, 0, "sin efecto")
	assert_equal([user.strike_ticks, simulation.state.missiles.size()], [150, 0], "sin bombas")


func _bombs(events: Array[RaceEvent]) -> int:
	return events.filter(func(event: RaceEvent) -> bool:
		return event.type == RaceEvent.Type.MISSILE_LAUNCHED and event.powerup == &"airstrike").size()


func test_airstrike_drops_eight_bombs_on_those_ahead() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 5)
	var user: VehicleState = Helper.place(simulation, 0, 100.0)
	for id: int in range(1, 5):
		Helper.place(simulation, id, 100.0 + id * 40.0)
	Helper.run(simulation, 1)
	var names: Array = Airstrike.targets(simulation.state, user).map(
			func(vehicle: VehicleState) -> int: return vehicle.id)
	assert_equal(names, [1, 2, 3], "los tres inmediatos de adelante")
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.AIRSTRIKE)
	events.append_array(Helper.run(simulation, 220))
	assert_equal(_bombs(events), 8, "ocho bombas")
	assert_equal(Helper.count(events, RaceEvent.Type.EXPLOSION, 0), 8, "todas explotan")
	assert_true(Helper.count(events, RaceEvent.Type.HIT) > 0, "alguna alcanza")
	assert_equal(user.integrity, 100, "el dueño intacto")
	assert_equal([user.strike_ticks, simulation.state.missiles.size()], [0, 0], "termina")


func test_airstrike_falls_back_to_those_behind() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	var user: VehicleState = Helper.place(simulation, 0, 100.0)
	var behind: VehicleState = Helper.place(simulation, 1, 60.0)
	Helper.run(simulation, 1)
	assert_equal(Airstrike.targets(simulation.state, user), [behind] as Array[VehicleState], "atrás")


func test_a_roof_protects_from_the_airstrike() -> void:
	# Techo bajo: la bomba nace arriba y explota contra él.
	_fixture.add_box(Vector3(0, 10, -160), Vector3(60, 1, 60))
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	Helper.place(simulation, 0, 60.0)
	var target: VehicleState = Helper.place(simulation, 1, 160.0)
	Helper.run(simulation, 1)
	var events: Array[RaceEvent] = _use(simulation, 0, Helper.AIRSTRIKE)
	events.append_array(Helper.run(simulation, 220))
	assert_equal(_bombs(events), 8, "ocho bombas")
	assert_equal(target.integrity, 100, "protegido")


func test_new_weapons_are_deterministic() -> void:
	var digests: Array[String] = []
	for index: int in 2:
		var simulation: RaceSimulation = Helper.create(_fixture, 3)
		Helper.place(simulation, 0, 100.0)
		Helper.place(simulation, 1, 80.0)
		Helper.place(simulation, 2, 140.0)
		Helper.run(simulation, 1)
		for powerup: int in [Helper.CANNON, Helper.MINES, Helper.AIRSTRIKE, Helper.EMP,
				Helper.FLARES, Helper.JUMP, Helper.NAPALM, Helper.GUN]:
			_use(simulation, 0, powerup)
			Helper.run(simulation, 20)
		Helper.run(simulation, 200)
		digests.append(simulation.state.digest())
	assert_equal(digests[1], digests[0], "igual")


func test_flares_and_strike_end_with_respawn() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = simulation.state.vehicles[0]
	vehicle.flare_ticks = 100
	vehicle.strike_ticks = 100
	Respawn.begin(vehicle, VehicleState.RespawnCause.MANUAL, simulation.track)
	assert_equal([vehicle.flare_ticks, vehicle.strike_ticks], [0, 0], "reaparición")
