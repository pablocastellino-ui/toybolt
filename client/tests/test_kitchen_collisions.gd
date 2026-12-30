extends "res://tests/base_test.gd"
## Colisiones y escala de la Cocina: rampas macizas, impactos pesados y medidas reales.

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const TrackBuilder: GDScript = preload("res://content/tracks/track_builder.gd")
const Room: GDScript = preload("res://content/tracks/kitchen/kitchen_room.gd")
const Table: GDScript = preload("res://content/tracks/kitchen/kitchen_table.gd")
const Counter: GDScript = preload("res://content/tracks/kitchen/kitchen_counter.gd")
const LooseObstacles: GDScript = preload("res://content/tracks/kitchen/kitchen_movables.gd")

const DT: float = SimClock.TICK_DELTA
const CAR_RADIUS: float = 0.85
const CAR_MASS: float = 3.5
const CAR_SPEED: float = 90.0
## Unidades por metro real.
const UNITS_PER_METER: float = 40.0
## Hundimiento del punto más bajo de un obstáculo golpeado: momentáneo al caer girando, y el
## que queda al final de la simulación.
const SINK: float = 0.8
const RESTING_SINK: float = 0.1

var _node: TrackBuilder
var _track: TrackDefinition
var _world: SimWorld


func after_each() -> void:
	if _node != null:
		_node.free()
		_node = null


func _load(id: String) -> void:
	after_each()
	_node = TrackRegistry.scene(id).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_node)
	_track = _node.build()
	_track.prepare()
	_world = _node.create_world()


func test_ramps_are_convex_and_floor_is_a_box() -> void:
	for id: String in TrackRegistry.layouts("kitchen"):
		_load(id)
		var ramps: int = 0
		for body: Node in _node.find_children("*", "StaticBody3D", false, false):
			if body.get_meta(SimWorld.SURFACE_META) != TrackBuilder.RAMP:
				continue
			ramps += 1
			for shape: Node in body.get_children():
				assert_true((shape as CollisionShape3D).shape is ConvexPolygonShape3D,
						"%s: rampa con %s" % [id, (shape as CollisionShape3D).shape])
		assert_equal(ramps, _node.ramps().size(), "%s: un cuerpo por rampa" % id)
		# Puntos del piso alejados de la calzada, contra las cuatro paredes.
		for x: float in [-330.0, 330.0]:
			for z: float in [-100.0, 100.0]:
				var query := PhysicsRayQueryParameters3D.create(Vector3(x, 3.0, z),
						Vector3(x, -3.0, z))
				var found: Dictionary = _node.get_world_3d().direct_space_state.intersect_ray(query)
				if found.is_empty() or absf((found["position"] as Vector3).y) > 0.1:
					continue
				var collider: CollisionObject3D = found["collider"]
				var owner: int = collider.shape_find_owner(found["shape"])
				assert_true(collider.shape_owner_get_shape(owner, 0) is BoxShape3D,
						"%s: el piso en %.0f, %.0f no es una caja" % [id, x, z])


func test_rays_follow_the_ramp_profiles() -> void:
	for id: String in TrackRegistry.layouts("kitchen"):
		_load(id)
		for ramp: Dictionary in _node.ramps():
			_check_profile(id, ramp)


# Cada tramo del perfil se mide en varios avances y corrimientos laterales.
func _check_profile(id: String, ramp: Dictionary) -> void:
	var start: float = _track.closest_offset(ramp["at"])
	var half: float = ramp["half"]
	var lateral: float = ramp.get("lateral", 0.0)
	var parts: Array[PackedVector2Array] = []
	if ramp.has("gap"):
		lateral = 0.0
		parts = TrackBuilder.jump_profile(ramp)
	else:
		var line := PackedVector2Array()
		for index: int in 8:
			line.append(Vector2(float(ramp["length"]), float(ramp["height"])) * index / 7.0)
		parts = [line]
	for part: PackedVector2Array in parts:
		for index: int in part.size() - 1:
			var near: Vector2 = part[index]
			var far: Vector2 = part[index + 1]
			for along: float in [0.1, 0.5, 0.9]:
				for across: float in [0.03, 0.3, 0.5, 0.7, 0.97]:
					var side: float = lateral - half + half * 2.0 * across
					var point: Vector3 = _node.at(start + near.x, side, near.y).lerp(
							_node.at(start + far.x, side, far.y), along)
					var hit: SimHit = _world.raycast(point + Vector3.UP * 3.0,
							point + Vector3.DOWN * 3.0)
					var where: String = "%s: rampa %.0f, avance %.1f, lado %+.1f" % [id, start,
							lerpf(near.x, far.x, along), side]
					assert_true(hit.hit, where + ": sin superficie")
					if hit.hit:
						assert_near(hit.position.y, point.y, 0.02, where)


func test_heavy_hits_do_not_push_obstacles_through_surfaces() -> void:
	var kinds: Array[String] = []
	for zone: Array in LooseObstacles.KINDS.values():
		for kind: String in zone:
			if not kinds.has(kind):
				kinds.append(kind)
	for id: String in TrackRegistry.layouts("kitchen"):
		_load(id)
		var places: Array[Vector3] = [
			_free_place(0.0, Vector2(-320, -200), Vector2(320, 240)),
			_free_place(Table.TOP, Vector2(Table.WEST, Table.NORTH), Vector2(Table.EAST, Table.SOUTH)),
			_free_place(Counter.TOP, Vector2(Counter.WEST, Counter.NORTH),
					Vector2(Counter.EAST, Counter.SOUTH)),
		]
		for place: Vector3 in places:
			assert_true(place.is_finite(), "%s: sin lugar libre" % id)
			if not place.is_finite():
				continue
			for kind: String in kinds:
				_check_hit(id, kind, place)


# Primer punto de la grilla con la superficie despejada delante y detrás (el auto va a -Z).
func _free_place(level: float, from: Vector2, to: Vector2) -> Vector3:
	var z: float = to.y - 8.0
	while z > from.y + 40.0:
		var x: float = from.x + 8.0
		while x < to.x - 8.0:
			if _is_free(Vector3(x, level, z)):
				return Vector3(x, level, z)
			x += 12.0
		z -= 12.0
	return Vector3.INF


func _is_free(place: Vector3) -> bool:
	for dx: float in [-4.0, 0.0, 4.0]:
		for dz: int in range(-32, 9, 4):
			var point: Vector3 = place + Vector3(dx, 0.0, dz)
			var hit: SimHit = _world.raycast(point + Vector3.UP * 12.0, point + Vector3.DOWN * 2.0)
			if not hit.hit or absf(hit.position.y - place.y) > 0.1:
				return false
	return true


func _check_hit(id: String, kind: String, place: Vector3) -> void:
	var def: MovableDef = load("res://content/movables/%s.tres" % kind) as MovableDef
	var spots: Array[MovableSpot] = [MovableSpot.new(def,
			place + Vector3.UP * (def.size.y * 0.5 + 0.05), Quaternion.IDENTITY)]
	var states: Array[MovableState] = Movables.create(spots)
	var state: MovableState = states[0]
	var position: Vector3 = place + Vector3(0.0, CAR_RADIUS, 6.0)
	var velocity := Vector3(0, 0, -CAR_SPEED)
	var level: float = place.y
	var struck: bool = false
	var lowest: float = INF
	var center: float = INF
	var last: float = INF
	for tick: int in 300:
		# Después de un tercio de segundo el auto ya siguió de largo.
		if tick < 20:
			position += velocity * DT
			var car := MovableVehicle.new()
			car.add_sphere(position - Vector3(0, 0, 0.55), CAR_RADIUS)
			car.add_sphere(position + Vector3(0, 0, 0.55), CAR_RADIUS)
			car.mass = CAR_MASS
			car.velocity = velocity
			car.motion = velocity * DT
			var impact: MovableImpact = Movables.collide_vehicle(states, spots, car, _world, DT)
			struck = struck or impact.hit
			velocity += impact.velocity_change
			position += impact.position_correction
		Movables.step(states, spots, _world, DT)
		# Fuera del mueble (o ya repuesto en su lugar) manda el piso o el mueble.
		if level > 0.0 and state.moved and not _covers(level, state.position):
			level = 0.0
		center = minf(center, state.position.y - level)
		last = _bottom(def, state) - level
		lowest = minf(lowest, last)
	var name: String = "%s: %s sobre %.2f" % [id, kind, place.y]
	assert_true(struck, name + ": el auto no lo toca")
	assert_true(center > 0.0, "%s: el centro cruza la superficie (%.2f)" % [name, center])
	assert_true(lowest > -SINK, "%s: se hunde %.2f" % [name, -lowest])
	assert_true(last > -RESTING_SINK, "%s: queda hundido %.2f" % [name, -last])


# Altura del punto más bajo.
func _bottom(def: MovableDef, state: MovableState) -> float:
	if def.shape == MovableDef.Shape.SPHERE:
		return state.position.y - def.size.x * 0.5
	var low: float = INF
	for point: Vector3 in MovableShape.extreme_points(def, Basis(state.rotation)):
		low = minf(low, state.position.y + point.y)
	return low


func _covers(level: float, point: Vector3) -> bool:
	return Counter.covers(point) if is_equal_approx(level, Counter.TOP) else Table.covers(point)


## Escala del entorno: 1 m real son 40 u y un auto de 7,5 cm mide 3 u.
func test_furniture_and_objects_keep_real_scale() -> void:
	_check_size("alto de la mesa", Table.TOP, 70.0, 80.0)
	_check_size("alto de la mesada", Counter.TOP, 85.0, 95.0)
	_check_size("alto del techo", Room.HEIGHT, 240.0, 300.0)
	_check_size("baldosa", Room.TILE_SIZE, 28.0, 32.0)
	_check_size("diámetro del plato", Table.PLATE_RADIUS * 2.0, 22.0, 28.0)
	_check_size("diámetro de la naranja", _size("orange").x, 6.5, 9.0)
	_check_size("alto de la lata", _size("can").y, 9.0, 13.0)
	_check_size("alto de la leche", _size("milk").y, 17.0, 25.0)
	_check_size("alto del cereal", _size("cereal").y, 24.0, 32.0)
	_check_size("alto de la taza", _size("cup").y, 7.0, 11.0)
	_check_size("diámetro de la nuez", _size("walnut").x, 3.0, 5.0)
	_check_size("largo de la caja de fósforos", _size("matchbox").x, 5.0, 7.0)


func _size(kind: String) -> Vector3:
	return (load("res://content/movables/%s.tres" % kind) as MovableDef).size


func _check_size(what: String, units: float, low: float, high: float) -> void:
	var centimeters: float = units / UNITS_PER_METER * 100.0
	assert_true(centimeters >= low and centimeters <= high,
			"%s: %.1f cm, fuera de %.1f a %.1f" % [what, centimeters, low, high])
