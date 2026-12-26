extends "res://tests/base_test.gd"

const ARCHETYPES_DIR: String = "res://content/vehicles/archetypes"

# Velocidad, aceleración, maniobra y peso (especificación funcional 3.2).
const EXPECTED: Dictionary[String, Array] = {
	"balanced": [5, 5, 5, 5],
	"light": [5, 7, 6, 2],
	"agile": [4, 6, 8, 2],
	"heavy": [7, 3, 3, 7],
}


func test_seconds_to_ticks() -> void:
	assert_equal(SimClock.seconds_to_ticks(2.0), 120, "2 s")
	assert_equal(SimClock.seconds_to_ticks(0.0), 0, "0 s")
	assert_equal(SimClock.seconds_to_ticks(0.99 / 60.0), 1, "redondeo hacia arriba")
	assert_equal(SimClock.seconds_to_ticks(1.4 / 60.0), 1, "redondeo hacia abajo")


func test_sanitize_clamps_out_of_range() -> void:
	var input := VehicleInput.new()
	input.throttle = 3.0
	input.brake = -1.0
	input.steer = -5.0
	input.pitch = 5.0
	input.sanitize()
	assert_equal(input.throttle, 1.0, "throttle")
	assert_equal(input.brake, 0.0, "brake")
	assert_equal(input.steer, -1.0, "steer")
	assert_equal(input.pitch, 1.0, "pitch")


func test_sanitize_replaces_non_finite() -> void:
	var input := VehicleInput.new()
	input.throttle = NAN
	input.brake = INF
	input.steer = -INF
	input.pitch = NAN
	input.sanitize()
	assert_equal(input.throttle, 0.0, "throttle")
	assert_equal(input.brake, 0.0, "brake")
	assert_equal(input.steer, 0.0, "steer")
	assert_equal(input.pitch, 0.0, "pitch")


func test_archetypes_match_specification() -> void:
	for archetype: String in EXPECTED:
		var stats := load(ARCHETYPES_DIR.path_join(archetype + ".tres")) as VehicleStats
		assert_true(stats != null, "%s no carga" % archetype)
		if stats == null:
			continue
		assert_true(stats.is_valid(), "%s no es válido" % archetype)
		assert_equal(
				[stats.speed, stats.acceleration, stats.handling, stats.weight],
				EXPECTED[archetype], archetype)


func test_stats_reject_invalid_values() -> void:
	var stats := VehicleStats.new()
	stats.speed = 6
	assert_true(not stats.is_valid(), "suma 21")
	stats.speed = 11
	stats.acceleration = 3
	stats.handling = 3
	stats.weight = 3
	assert_equal(stats.total(), 20, "total")
	assert_true(not stats.is_valid(), "valor mayor que 10")


func test_duplicate_state_is_independent() -> void:
	var original := VehicleState.new()
	original.id = 3
	original.position = Vector3(1, 2, 3)
	original.rotation = Quaternion(Vector3.UP, 1.0)
	original.linear_velocity = Vector3(4, 5, 6)
	original.angular_velocity = Vector3(7, 8, 9)
	original.integrity = 40
	original.category = VehicleState.Category.AIR
	original.grounded = true
	original.drift_ticks = 11
	original.turbo_ticks = 12
	original.respawn_ticks = 13
	original.cruise_speed = 14.0
	original.inventory = PackedInt32Array([2, 0])
	original.checkpoints_passed = 7
	original.track_offset = 15.0
	var copy: VehicleState = original.duplicate_state()
	for property: Dictionary in original.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: StringName = property["name"]
			assert_equal(copy.get(name), original.get(name), name)
	copy.inventory.append(1)
	assert_equal(original.inventory.size(), 2, "inventario independiente")
	copy.integrity = 10
	assert_equal(original.integrity, 40, "original intacto")
