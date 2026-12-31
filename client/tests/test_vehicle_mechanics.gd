extends "res://tests/base_test.gd"
## Turbo, velocidades máximas, daño por choque, alas, altura de vuelo, rebote y su paso por la red.

const Helper: GDScript = preload("res://tests/race_helper.gd")
const Fixture: GDScript = preload("res://tests/track_fixture.gd")

var _fixture: Fixture


func before_each() -> void:
	_fixture = Fixture.create_flat()


func after_each() -> void:
	_fixture.dispose()


func _input(throttle: float = 0.0, pitch: float = 0.0) -> VehicleInput:
	var input := VehicleInput.new()
	input.throttle = throttle
	input.pitch = pitch
	return input


# Dos vehículos casi juntos, de costado, que se cierran a la velocidad pedida.
func _facing(closing: float, category: VehicleState.Category = Helper.GROUND,
		first: String = "balanced", second: String = "balanced") -> RaceSimulation:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, category)
	simulation.config.participants[0].stats = Helper.RaceSetup.archetype(first)
	simulation.config.participants[1].stats = Helper.RaceSetup.archetype(second)
	_meet(simulation, closing)
	return simulation


# closing va en u/s de diseño: se escala como los umbrales de la categoría.
func _meet(simulation: RaceSimulation, closing: float) -> void:
	var a: VehicleState = Helper.place(simulation, 0, 100.0, -0.7)
	var b: VehicleState = Helper.place(simulation, 1, 100.0, 0.7)
	closing *= simulation.config.tuning_for(a.category).speed_scale
	a.linear_velocity = Vector3(closing * 0.5, 0, 0)
	b.linear_velocity = Vector3(-closing * 0.5, 0, 0)


func _resolve(simulation: RaceSimulation) -> Array[RaceEvent]:
	var events: Array[RaceEvent] = []
	VehicleCollisions.resolve(simulation.state, simulation.config, simulation.world, events,
			simulation.track)
	return events


func test_turbo_is_one_and_a_half_times_max_speed() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 20.0)
	var tuning: VehicleTuning = simulation.config.ground_tuning
	var maximum: float = tuning.max_speed_for(simulation.config.participants[0].stats)
	assert_equal(maximum, 90.0, "velocidad de referencia")
	for index: int in 120:
		vehicle.turbo_ticks = 60
		Helper.run(simulation, 1, {0: _input(1.0)})
	var speed: float = Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length()
	assert_true(absf(speed - 135.0) < 0.5, "turbo a %f" % speed)


func test_top_speeds_of_the_three_categories() -> void:
	var config: RaceConfig = Helper.RaceSetup.create(1, Helper.GROUND)
	var balanced: VehicleStats = Helper.RaceSetup.archetype("balanced")
	var found := PackedFloat32Array()
	for tuning: VehicleTuning in [config.ground_tuning, config.air_tuning, config.space_tuning]:
		found.append(tuning.max_speed_for(balanced))
		assert_equal(tuning.turbo_speed_factor, 1.5, "turbo")
	assert_true(is_equal_approx(found[0], 90.0), "autos %f" % found[0])
	assert_true(is_equal_approx(found[1], 99.0), "aviones %f" % found[1])
	assert_true(absf(found[2] - 118.585) < 0.01, "naves %f" % found[2])


func test_strong_bump_damages_and_graze_does_not() -> void:
	var simulation: RaceSimulation = _facing(11.0)
	assert_equal(Helper.count(_resolve(simulation), RaceEvent.Type.BUMP_DAMAGE), 0, "roce")
	assert_equal(simulation.state.vehicles[0].integrity, 100, "sin daño")
	_meet(simulation, 30.0)
	var events: Array[RaceEvent] = _resolve(simulation)
	assert_equal(Helper.count(events, RaceEvent.Type.BUMP_DAMAGE), 2, "dañan los dos")
	assert_equal(simulation.state.vehicles[0].integrity, 91, "9 de daño")
	assert_equal(simulation.state.vehicles[0].immunity_ticks, 0, "no da inmunidad")


func test_bumps_accumulate_after_the_wait() -> void:
	var simulation: RaceSimulation = _facing(30.0)
	_resolve(simulation)
	_meet(simulation, 30.0)
	simulation.state.vehicles[0].bump_ticks = 1
	simulation.state.vehicles[1].bump_ticks = 1
	assert_equal(Helper.count(_resolve(simulation), RaceEvent.Type.BUMP_DAMAGE), 0, "en espera")
	Helper.run(simulation, 1)
	_meet(simulation, 30.0)
	_resolve(simulation)
	assert_equal(simulation.state.vehicles[0].integrity, 82, "se acumula")


func test_lighter_vehicle_takes_more_damage_up_to_the_cap() -> void:
	var simulation: RaceSimulation = _facing(80.0, Helper.GROUND, "light", "heavy")
	_resolve(simulation)
	var light: int = 100 - simulation.state.vehicles[0].integrity
	var heavy: int = 100 - simulation.state.vehicles[1].integrity
	assert_true(light > heavy and light <= 20 and heavy > 0, "%d y %d" % [light, heavy])


func test_armor_and_immunity_block_bump_damage() -> void:
	var simulation: RaceSimulation = _facing(60.0)
	var first: VehicleState = simulation.state.vehicles[0]
	var second: VehicleState = simulation.state.vehicles[1]
	first.armor_ticks = 100
	second.immunity_ticks = 100
	assert_equal(Helper.count(_resolve(simulation), RaceEvent.Type.BUMP_DAMAGE), 0, "protegidos")
	assert_equal(first.integrity + second.integrity, 200, "sin daño")
	assert_equal(first.armor_ticks, 100, "el blindaje no se gasta")


func test_bump_wrecks_at_zero_and_prediction_never_damages() -> void:
	var simulation: RaceSimulation = _facing(60.0)
	simulation.state.vehicles[0].integrity = 1
	var events: Array[RaceEvent] = NetPredictionStep.collide(simulation.state.vehicles, 0,
			simulation.config, simulation.world, 1, true)
	assert_equal(Helper.count(events, RaceEvent.Type.BUMP_DAMAGE), 0, "predicción")
	assert_equal(simulation.state.vehicles[0].integrity, 1, "intacto")
	_meet(simulation, 60.0)
	events = _resolve(simulation)
	assert_equal(Helper.count(events, RaceEvent.Type.WRECKED, 0), 1, "desarme")
	assert_equal(Helper.count(events, RaceEvent.Type.RESPAWN_STARTED, 0), 1, "reaparece")
	assert_equal(simulation.state.vehicles[0].respawn_cause,
			VehicleState.RespawnCause.WRECK, "causa")


func test_cars_head_on_at_90_do_not_cross() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2)
	# Varios desfases, para que el paso caiga en distintos puntos del encuentro.
	for gap: float in [12.0, 12.7, 13.4, 14.1]:
		var a: VehicleState = Helper.place(simulation, 0, 100.0)
		var b: VehicleState = Helper.place(simulation, 1, 100.0 + gap)
		b.rotation = VehicleMotion.rotation_from(Vector3.BACK, Vector3.UP)
		a.linear_velocity = Vector3(0, 0, -90)
		b.linear_velocity = Vector3(0, 0, 90)
		for index: int in 30:
			a.turbo_ticks = 60
			b.turbo_ticks = 60
			Helper.run(simulation, 1, {0: _input(1.0), 1: _input(1.0)})
			if a.position.z <= b.position.z:
				assert_true(false, "se atraviesan con %f en el paso %d" % [gap, index])
				break
		assert_true(a.position.z > b.position.z, "orden con %f" % gap)


func test_planes_collide_with_wings_only_on_the_same_level() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var a: VehicleState = Helper.place(simulation, 0, 100.0, -2.0)
	var b: VehicleState = Helper.place(simulation, 1, 100.0, 2.0)
	_resolve(simulation)
	assert_true(b.position.x - a.position.x > 4.1, "las alas no chocan: %f %f"
			% [a.position.x, b.position.x])
	a = Helper.place(simulation, 0, 100.0, -1.0)
	b = Helper.place(simulation, 1, 100.0, 1.0)
	b.position.y += simulation.config.air_tuning.spawn_heights[1] \
			- simulation.config.air_tuning.spawn_heights[0]
	var before: Array[Vector3] = [a.position, b.position]
	_resolve(simulation)
	assert_equal([a.position, b.position], before, "niveles distintos")


func test_wing_brushing_a_pole_deflects_without_trapping() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	_fixture.add_box(Vector3(2.0, 10, -130), Vector3(0.4, 20, 0.4))
	var plane: VehicleState = Helper.place(simulation, 0, 100.0)
	Helper.run(simulation, 110)
	assert_true(plane.position.z < -155.0, "trabado en %f" % plane.position.z)
	assert_true(plane.position.x < -0.2, "no se aparta: %f" % plane.position.x)


func test_height_follows_the_stick_and_stays_on_release() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	var plane: VehicleState = Helper.place(simulation, 0, 20.0)
	var tuning: VehicleTuning = simulation.config.air_tuning
	assert_equal([tuning.min_height, tuning.max_height], [4.0, 28.0], "RF-88")
	var from: float = plane.flight_height
	Helper.run(simulation, 30, {0: _input(0.0, 1.0)})
	assert_true(absf(plane.flight_height - from - tuning.climb_rate * 0.5) < 0.5,
			"mientras se mantiene sube: %f" % plane.flight_height)
	var kept: float = plane.flight_height
	var highest: float = 0.0
	for index: int in 60:
		Helper.run(simulation, 1)
		highest = maxf(highest, plane.position.y)
	assert_equal(plane.flight_height, kept, "al soltar conserva la altura")
	assert_true(absf(plane.position.y - kept) < 0.2, "altura %f de %f" % [plane.position.y, kept])
	assert_true(highest < kept + 0.5, "se pasa al soltar: %f" % highest)
	Helper.run(simulation, 1, {0: _input(0.0, 0.1)})
	assert_equal(plane.flight_height, kept, "zona muerta")
	Helper.run(simulation, 30, {0: _input(0.0, -0.5)})
	assert_true(absf(kept - plane.flight_height - tuning.climb_rate * 0.25) < 0.5,
			"en proporción al mando: %f" % plane.flight_height)


func test_height_limits_and_full_range_time() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	var plane: VehicleState = Helper.place(simulation, 0, 20.0)
	Helper.run(simulation, 90, {0: _input(0.0, -1.0)})
	assert_equal(plane.flight_height, 4.0, "tope inferior")
	Helper.run(simulation, 96, {0: _input(0.0, 1.0)})
	assert_equal(plane.flight_height, 28.0, "tope superior")
	assert_true(plane.position.y > 27.0, "en 1,6 s: %f" % plane.position.y)
	var highest: float = 0.0
	for index: int in 90:
		Helper.run(simulation, 1, {0: _input(0.0, 1.0)})
		highest = maxf(highest, plane.position.y)
	assert_true(highest <= 28.01, "nunca más de 28: %f" % highest)


func test_blocked_height_does_not_run_ahead() -> void:
	_fixture.add_box(Vector3(0, 14.0, -100), Vector3(40, 1, 200))
	var simulation: RaceSimulation = Helper.create(_fixture, 1, Helper.AIR)
	var plane: VehicleState = Helper.place(simulation, 0, 20.0)
	Helper.run(simulation, 60, {0: _input(0.0, 1.0)})
	assert_true(plane.flight_height <= plane.position.y + AirProfile.HEIGHT_LEASH + 0.01,
			"cargada en %f a %f" % [plane.flight_height, plane.position.y])
	assert_true(plane.position.y < 13.0, "no atraviesa: %f" % plane.position.y)


func test_grid_alternates_heights() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 8, Helper.AIR)
	for vehicle: VehicleState in simulation.state.vehicles:
		assert_equal(vehicle.flight_height, 6.0 if vehicle.id % 2 == 0 else 14.0, "salida")


func test_fall_bounces_once_and_settles() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 50.0)
	vehicle.position.y += 4.0
	vehicle.grounded = false
	vehicle.linear_velocity = Vector3(0, 0, -30)
	var events: Array[RaceEvent] = []
	var apex: float = 0.0
	var landed: bool = false
	for index: int in 180:
		events.append_array(Helper.run(simulation, 1, {0: _input(1.0)}))
		landed = landed or vehicle.bounce_ticks > 0
		if landed:
			apex = maxf(apex, vehicle.position.y)
	assert_equal(Helper.count(events, RaceEvent.Type.LANDED), 1, "un solo rebote")
	assert_true(vehicle.landing_speed > 15.0, "fuerza %f" % vehicle.landing_speed)
	assert_true(apex > 1.45 and apex < 2.0, "altura del saltito %f" % apex)
	assert_true(vehicle.grounded and vehicle.air_ticks == 0 and vehicle.bounce_ticks == 0,
			"termina apoyado")
	assert_true(absf(vehicle.position.y - 1.15) < 0.1, "altura %f" % vehicle.position.y)
	assert_true(vehicle.linear_velocity.z < -50.0, "sigue avanzando: %f" % vehicle.linear_velocity.z)


func test_small_drop_does_not_bounce() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture)
	var vehicle: VehicleState = Helper.place(simulation, 0, 50.0)
	vehicle.position.y += 0.6
	vehicle.grounded = false
	var events: Array[RaceEvent] = Helper.run(simulation, 120)
	assert_equal(Helper.count(events, RaceEvent.Type.LANDED), 0, "sin rebote")


func test_new_fields_and_long_offset_travel_over_the_network() -> void:
	var simulation: RaceSimulation = Helper.create(_fixture, 2, Helper.AIR)
	var state: RaceState = simulation.state
	for vehicle: VehicleState in state.vehicles:
		vehicle.flight_height = 27.25
		vehicle.track_offset = 4400.0
		vehicle.bump_ticks = 17
	var data: PackedByteArray = NetStateCodec.encode(state, [], 1, 0, 0)
	var packet: Dictionary = NetStateCodec.decode(data, PackedInt32Array([1, 1]))
	var vehicles: Array[VehicleState] = packet["vehicles"]
	for seen: VehicleState in vehicles:
		assert_equal([seen.flight_height, seen.track_offset], [27.25, 4400.0],
				"vehículo %d" % seen.id)
	assert_equal(vehicles[0].bump_ticks, 17, "espera propia")
	var car := VehicleState.new()
	car.air_ticks = 4
	car.bounce_ticks = 12
	car.landing_speed = 19.0
	car.falling = true
	var writer := NetWriter.new()
	NetStateCodec.write_own(writer, car)
	var copy := VehicleState.new()
	var reader := NetReader.new(writer.data())
	NetStateCodec.read_own(reader, copy)
	assert_true(reader.finished(), "longitud exacta")
	assert_equal([copy.air_ticks, copy.bounce_ticks, copy.landing_speed], [4, 12, 19.0], "rebote")
	assert_true(copy.falling, "caída")


func test_two_wheels_rise_wobble_and_settle() -> void:
	assert_equal(Tilt.angle(0), 0.0, "apoyado")
	var highest: float = 0.0
	var lowest: float = INF
	for left: int in range(Tilt.TICKS, 0, -1):
		var angle: float = rad_to_deg(Tilt.angle(left))
		assert_equal(Tilt.angle(-left), -Tilt.angle(left), "simétrico")
		if left < Tilt.TICKS - 15 and left > 17:
			highest = maxf(highest, angle)
			lowest = minf(lowest, angle)
	assert_true(highest > 34.0 and lowest < 26.0, "tambalea entre %.0f y %.0f" % [lowest, highest])
	assert_true(absf(Tilt.angle(1)) < deg_to_rad(1.0), "vuelve a apoyar")


## El cuerpo roza una rampa curva: un contacto sin punto no puede frenarlo en seco.
func test_grazing_a_curved_ramp_never_stops_the_car() -> void:
	const RADIUS: float = 135.0
	for case: Array in [[10.0, 81.0], [15.0, 61.0], [15.0, 63.0], [15.0, 67.0]]:
		var length: float = RADIUS * sin(deg_to_rad(case[0]))
		var count: int = ceili(length / 2.0)
		var faces := PackedVector3Array()
		for index: int in count:
			var near: float = length * index / count
			var far: float = length * (index + 1) / count
			var low: float = RADIUS - sqrt(RADIUS * RADIUS - near * near)
			var high: float = RADIUS - sqrt(RADIUS * RADIUS - far * far)
			var a := Vector3(-10, low, -200.0 - near)
			var b := Vector3(-10, high, -200.0 - far)
			var c := Vector3(10, high, -200.0 - far)
			var d := Vector3(10, low, -200.0 - near)
			faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		var body := StaticBody3D.new()
		body.add_child(collision)
		_fixture.root.add_child(body)
		var simulation: RaceSimulation = Helper.create(_fixture)
		var vehicle: VehicleState = Helper.place(simulation, 0, 150.0)
		var speed: float = case[1]
		vehicle.linear_velocity = Vector3(0, 0, -speed)
		var slowest: float = INF
		while -vehicle.position.z < 200.0 + length + 5.0 and simulation.state.tick < 200:
			if -vehicle.position.z < 200.0 + length - 6.0:
				vehicle.linear_velocity = vehicle.linear_velocity.normalized() * speed
				vehicle.turbo_ticks = 30 if speed > 60.0 else 0
			Helper.run(simulation, 1, {0: _input(1.0)})
			slowest = minf(slowest, vehicle.linear_velocity.length())
		assert_true(slowest > speed - 5.0, "%s: baja a %.1f" % [case, slowest])
		body.free()
