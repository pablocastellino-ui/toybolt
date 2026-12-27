extends "res://tests/base_test.gd"
## Obstáculos sueltos (RF-86): reposo, choques, rodadura, reposición y determinismo.

const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const DT: float = SimClock.TICK_DELTA
const CAR_RADIUS: float = 0.85

var _fixture: Fixture
var _spots: Array[MovableSpot] = []
var _states: Array[MovableState] = []


func before_each() -> void:
	_fixture = Fixture.create_flat()
	_spots = []
	_states = []


func after_each() -> void:
	_fixture.dispose()


func _def(id: String) -> MovableDef:
	return load("res://content/movables/%s.tres" % id) as MovableDef


## Coloca el cuerpo apoyado en el piso, salvo que se dé otra altura.
func _add(id: String, x: float, z: float, y: float = -1.0,
		rotation: Quaternion = Quaternion.IDENTITY) -> MovableState:
	var def: MovableDef = _def(id)
	var height: float = y if y >= 0.0 else def.size.y * 0.5
	_spots.append(MovableSpot.new(def, Vector3(x, height, z), rotation))
	var state: MovableState = Movables.create(_spots)[_spots.size() - 1]
	_states.append(state)
	return state


func _run(ticks: int, vehicles: PackedVector3Array = PackedVector3Array()) -> void:
	for _tick: int in ticks:
		Movables.step(_states, _spots, _fixture.world, DT, vehicles)


func _car(position: Vector3, velocity: Vector3, mass: float = 2.0) -> MovableVehicle:
	var car := MovableVehicle.new()
	var half := Vector3(0, 0, 0.55)
	car.add_sphere(position - half, CAR_RADIUS)
	car.add_sphere(position + half, CAR_RADIUS)
	car.mass = mass
	car.velocity = velocity
	car.motion = velocity * DT
	return car


func _hit(car: MovableVehicle) -> MovableImpact:
	return Movables.collide_vehicle(_states, _spots, car, _fixture.world, DT)


## Auto que avanza hacia -Z y aplica lo que le devuelven los obstáculos.
func _drive(start: Vector3, speed: float, ticks: int, mass: float = 2.0) -> Vector3:
	var position: Vector3 = start
	var velocity := Vector3(0, 0, -speed)
	for _tick: int in ticks:
		position += velocity * DT
		var impact: MovableImpact = _hit(_car(position, velocity, mass))
		velocity += impact.velocity_change
		position += impact.position_correction
		_run(1)
	return velocity


func _energy() -> float:
	var total: float = 0.0
	for state: MovableState in _states:
		var def: MovableDef = _spots[state.id].def
		var local: Vector3 = state.angular_velocity * Basis(state.rotation)
		total += 0.5 * def.mass * state.linear_velocity.length_squared()
		total += 0.5 * local.dot(local * MovableShape.inertia(def))
		total += def.mass * Movables.GRAVITY * state.position.y
	return total


func test_catalog_loads() -> void:
	for id: String in ["cork", "can", "jar", "cup", "orange", "walnut", "milk", "cereal",
			"sugar", "matchbox"]:
		var def: MovableDef = _def(id)
		assert_true(def != null and def.id == StringName(id) and def.mass > 0.0, id)
		assert_true(MovableShape.bounding_radius(def) <= Movables.MAX_RADIUS, "%s muy grande" % id)


func test_resting_bodies_stay_put_and_sleep() -> void:
	var ids: Array[String] = ["cork", "can", "jar", "cup", "orange", "walnut", "milk",
			"cereal", "sugar", "matchbox"]
	for index: int in ids.size():
		var state: MovableState = _add(ids[index], index * 12.0, 0.0)
		Movables.wake(state)
	_run(60)
	for state: MovableState in _states:
		var id: StringName = _spots[state.id].def.id
		assert_true(state.sleeping, "%s no se duerme" % id)
		assert_true(state.position.distance_to(_spots[state.id].position) < 0.1,
				"%s se desliza: %s" % [id, state.position])
		assert_true(not state.moved, "%s marcado como movido" % id)


func test_dropped_bodies_settle_and_sleep() -> void:
	var tilt := Quaternion(Vector3(1, 0, 1).normalized(), 0.6)
	_add("milk", 0.0, 0.0, 8.0, tilt)
	_add("cup", 20.0, 0.0, 5.0, tilt)
	_add("sugar", 40.0, 0.0, 4.0, tilt)
	for state: MovableState in _states:
		Movables.wake(state)
	_run(360)
	for state: MovableState in _states:
		assert_true(state.sleeping, "%s sigue despierto %s %s" % [_spots[state.id].def.id,
				state.linear_velocity, state.angular_velocity])
		assert_true(state.position.y > 0.4, "hundido: %s" % state.position)


func test_vehicle_impact_conserves_linear_momentum() -> void:
	var can: MovableState = _add("can", 0.0, 0.0)
	var car: MovableVehicle = _car(Vector3(0.3, 2.2, 2.2), Vector3(0, 0, -30))
	var impact: MovableImpact = _hit(car)
	assert_true(impact.hit and impact.closing_speed > 20.0, "sin choque")
	var before: Vector3 = car.velocity * car.mass
	var after: Vector3 = (car.velocity + impact.velocity_change) * car.mass \
			+ can.linear_velocity * _spots[0].def.mass
	assert_true(before.distance_to(after) < 0.5, "momento %s -> %s" % [before, after])


func test_light_body_leaves_faster_and_slows_the_car_less() -> void:
	var light: MovableState = _add("sugar", 0.0, 0.0)
	var light_impact: MovableImpact = _hit(_car(Vector3(0, 0.85, 1.9), Vector3(0, 0, -30)))
	var heavy: MovableState = _add("milk", 50.0, 0.0)
	var heavy_impact: MovableImpact = _hit(_car(Vector3(50, 0.85, 2.5), Vector3(0, 0, -30)))
	assert_true(-light.linear_velocity.z > -heavy.linear_velocity.z,
			"liviano %s pesado %s" % [light.linear_velocity, heavy.linear_velocity])
	assert_true(light_impact.velocity_change.z < 3.0, "el azúcar frena demasiado")
	assert_true(heavy_impact.velocity_change.z > 4.0,
			"la leche casi no frena: %s" % heavy_impact.velocity_change)


func test_small_body_does_not_lift_the_car() -> void:
	_add("matchbox", 0.0, 0.0)
	var impact: MovableImpact = _hit(_car(Vector3(0, 0.85, 1.8), Vector3(0, 0, -60)))
	assert_true(impact.hit and impact.velocity_change.y == 0.0, "levanta el auto")


func test_tall_box_spins_according_to_hit_height() -> void:
	var low: MovableState = _add("cereal", 0.0, 0.0)
	_hit(_car(Vector3(0, 0.85, 2.5), Vector3(0, 0, -40)))
	var high: MovableState = _add("cereal", 50.0, 0.0)
	_hit(_car(Vector3(50, 9.5, 2.5), Vector3(0, 0, -40)))
	# Avance hacia -Z: girar en -X vuelca hacia adelante.
	assert_true(low.angular_velocity.x > 2.0, "abajo: %s" % low.angular_velocity)
	assert_true(high.angular_velocity.x < -2.0, "arriba: %s" % high.angular_velocity)


func test_sphere_rolls_and_stops() -> void:
	var orange: MovableState = _add("orange", 0.0, 0.0)
	Movables.wake(orange)
	orange.linear_velocity = Vector3(0, 0, -20)
	_run(60)
	var speed: float = orange.linear_velocity.length()
	var rim: float = orange.angular_velocity.length() * 1.5
	assert_true(speed > 3.0 and speed < 18.0, "velocidad %f" % speed)
	assert_true(absf(rim - speed) < speed * 0.1, "no rueda: v %f, wr %f" % [speed, rim])
	_run(420)
	assert_true(orange.sleeping, "no frena: %s" % orange.linear_velocity)


func test_lying_can_rolls() -> void:
	var lying := Quaternion(Vector3.FORWARD, PI * 0.5)
	var can: MovableState = _add("can", 0.0, 0.0, 1.3, lying)
	Movables.wake(can)
	# Eje en X: rueda avanzando hacia -Z.
	can.linear_velocity = Vector3(0, 0, -15)
	_run(60)
	assert_true(can.position.z < -8.0, "no avanza: %s" % can.position)
	assert_true(can.angular_velocity.x < -3.0, "no rueda: %s" % can.angular_velocity)
	assert_true(absf(-can.angular_velocity.x * 1.3 + can.linear_velocity.z) < 1.5, "patina")


func test_fast_bodies_do_not_cross_wall_or_floor() -> void:
	_fixture.add_box(Vector3(0, 5, -20), Vector3(200, 10, 0.5))
	var ids: Array[String] = ["cork", "sugar", "matchbox", "orange", "can"]
	for index: int in ids.size():
		var state: MovableState = _add(ids[index], index * 10.0 - 20.0, 0.0, 4.0)
		Movables.wake(state)
		state.linear_velocity = Vector3(0, 0, -110)
		var falling: MovableState = _add(ids[index], index * 10.0 - 20.0, 30.0, 6.0)
		Movables.wake(falling)
		falling.linear_velocity = Vector3(0, -110, 0)
	for _tick: int in 120:
		_run(1)
		for state: MovableState in _states:
			assert_true(state.position.z > -19.8 and state.position.y > 0.1,
					"%s atraviesa: %s" % [_spots[state.id].def.id, state.position])


func test_fast_car_does_not_pass_through_matchbox() -> void:
	var box: MovableState = _add("matchbox", 0.0, -20.0)
	var z: float = 0.0
	for _tick: int in 30:
		z -= 1.5
		_hit(_car(Vector3(0, 0.85, z), Vector3(0, 0, -90)))
		_run(1)
		assert_true(box.position.z < z - 0.5, "atravesada: caja %f, auto %f" % [box.position.z, z])
	assert_true(box.moved, "no se movió")


func test_body_against_wall_is_not_crushed() -> void:
	_fixture.add_box(Vector3(0, 5, -6), Vector3(50, 10, 1))
	var milk: MovableState = _add("milk", 0.0, -4.0)
	var position := Vector3(0, 0.85, 3.0)
	for _tick: int in 90:
		position.z -= 0.5
		var impact: MovableImpact = _hit(_car(position, Vector3(0, 0, -30), 3.5))
		position += impact.position_correction
		_run(1)
		assert_true(milk.position.z > -5.6, "cruza la pared: %s" % milk.position)
		assert_true(milk.linear_velocity.length() <= Movables.MAX_SPEED + 0.01, "explota")


func test_chain_collision_wakes_and_moves_the_next_can() -> void:
	_add("can", 0.0, 0.0)
	var second: MovableState = _add("can", 0.0, -6.0)
	var third: MovableState = _add("orange", 0.0, -11.0)
	_drive(Vector3(0, 0.85, 4.0), 40.0, 45)
	assert_true(second.moved, "la segunda lata no se movió: %s" % second.position)
	assert_true(third.moved, "la naranja no se movió: %s" % third.position)


func test_fallen_body_returns_only_without_vehicles_nearby() -> void:
	var cork: MovableState = _add("cork", 0.0, 0.0)
	Movables.wake(cork)
	cork.position = Vector3(3000, 1, 0)
	var near := PackedVector3Array([Vector3(10, 0, 0)])
	_run(180, near)
	assert_true(cork.position.y < -15.0 and cork.sleeping, "no cayó: %s" % cork.position)
	_run(1)
	assert_true(cork.position == _spots[0].position and not cork.moved, "no volvió")


func test_lost_body_returns_after_twenty_seconds() -> void:
	var sugar: MovableState = _add("sugar", 0.0, 0.0)
	sugar.position = Vector3(30, 0.65, 0)
	sugar.moved = true
	var near := PackedVector3Array([Vector3(40, 0, 0)])
	_run(Movables.LOST_TICKS + 10, near)
	assert_true(sugar.position.x == 30.0, "volvió con un auto cerca")
	_run(1, PackedVector3Array([Vector3(500, 0, 0)]))
	assert_true(sugar.position == _spots[0].position, "no volvió")


func _scatter() -> void:
	var ids: Array[String] = ["cork", "can", "jar", "cup", "orange", "walnut", "milk",
			"cereal", "sugar", "matchbox"]
	for index: int in ids.size():
		var tilt := Quaternion(Vector3(1, 2, 3).normalized(), index * 0.7)
		var state: MovableState = _add(ids[index], (index % 5) * 6.0, floorf(index / 5.0) * 8.0,
				7.0 + index % 3, tilt)
		Movables.wake(state)
		state.linear_velocity = Vector3(12.0 - index * 3.0, 0.0, 6.0 - index)
		state.angular_velocity = Vector3(index - 4.0, 3.0, 5.0 - index)


func test_energy_never_grows() -> void:
	_scatter()
	var lowest: float = _energy()
	var worst: float = 0.0
	for _tick: int in 600:
		_run(1)
		var energy: float = _energy()
		worst = maxf(worst, energy - lowest)
		lowest = minf(lowest, energy)
	# Margen: la corrección de penetración levanta un poco los cuerpos.
	assert_true(worst < 40.0, "la energía creció %f" % worst)


func _replay() -> Array:
	_spots = []
	_states = []
	_scatter()
	for tick: int in 180:
		_hit(_car(Vector3(6, 0.85, 30.0 - tick * 0.7), Vector3(0, 0, -42)))
		_run(1)
	var values: Array = []
	for state: MovableState in _states:
		for property: Dictionary in state.get_property_list():
			if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				values.append(state.get(property["name"]))
	return values


func test_two_runs_give_equal_states() -> void:
	var first: Array = _replay()
	assert_true(var_to_bytes(first) == var_to_bytes(_replay()), "no es determinista")


func test_duplicate_state_is_independent() -> void:
	var can: MovableState = _add("can", 0.0, 0.0)
	var copy: MovableState = can.duplicate_state()
	can.position = Vector3(9, 9, 9)
	can.sleeping = false
	can.lost_ticks = 5
	assert_true(copy.position == _spots[0].position and copy.sleeping and copy.lost_ticks == 0,
			"comparte datos")
