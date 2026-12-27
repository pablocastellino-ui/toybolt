extends "res://tests/base_test.gd"
## Opciones gráficas y su guardado (RF-83).

const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")

const PATH: String = "user://test_options.json"


func before_each() -> void:
	after_each()


func after_each() -> void:
	for file: String in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func test_levels_set_their_values() -> void:
	var expected: Array[Array] = [
		[GraphicsQuality.Level.LOW, false, GraphicsQuality.Antialiasing.FXAA, 75],
		[GraphicsQuality.Level.MEDIUM, false, GraphicsQuality.Antialiasing.MSAA_2X, 100],
		[GraphicsQuality.Level.HIGH, true, GraphicsQuality.Antialiasing.MSAA_4X, 100],
	]
	var settings: GraphicsSettings = GraphicsSettings.new()
	settings.flashes_percent = 50
	for row: Array in expected:
		settings.set_level(row[0])
		assert_equal([settings.shadows, settings.screen_reflections, settings.antialiasing,
				settings.scale_percent], row, "nivel %d" % row[0])
		assert_true(not settings.is_adjusted())
		assert_equal(settings.flashes_percent, 50, "los destellos no dependen del nivel")


func test_defaults_are_high() -> void:
	var settings: GraphicsSettings = GraphicsSettings.new()
	assert_equal(settings.level, GraphicsQuality.Level.HIGH)
	assert_true(not settings.is_adjusted())
	assert_equal(settings.flashes_percent, 100)


func test_single_change_keeps_the_level() -> void:
	var settings: GraphicsSettings = GraphicsSettings.new()
	settings.scale_percent = 50
	assert_equal(settings.level, GraphicsQuality.Level.HIGH)
	assert_true(settings.is_adjusted())
	settings.set_level(GraphicsQuality.Level.HIGH)
	assert_equal(settings.scale_percent, 100)
	assert_true(not settings.is_adjusted())


func test_save_and_load() -> void:
	var saved: GraphicsSettings = _settings()
	saved.set_level(GraphicsQuality.Level.LOW)
	saved.save()
	saved.set_level(GraphicsQuality.Level.MEDIUM)
	saved.shadows = GraphicsQuality.Level.HIGH
	saved.screen_reflections = true
	saved.antialiasing = GraphicsQuality.Antialiasing.FXAA
	saved.scale_percent = 50
	saved.flashes_percent = 0
	saved.save()
	assert_true(not FileAccess.file_exists(PATH + ".tmp"), "queda el temporal")
	var loaded: GraphicsSettings = _load()
	assert_equal(_values(loaded), _values(saved), "debe reemplazar el archivo anterior")


func test_missing_file_gives_defaults() -> void:
	assert_equal(_values(_load()), _values(GraphicsSettings.new()))


func test_damaged_file_gives_defaults() -> void:
	for content: String in ["", "{", "no es JSON", "[1, 2]", "null", "{\"level\": 0}",
			"{\"version\": 99, \"level\": 0}", "{\"version\": \"1\", \"level\": 0}"]:
		_write(content.to_utf8_buffer())
		assert_equal(_values(_load()), _values(GraphicsSettings.new()), content)
	_write(PackedByteArray([0xff, 0xfe, 0x00, 0xc3, 0x28, 0x80]))
	assert_equal(_values(_load()), _values(GraphicsSettings.new()), "binario")


func test_out_of_range_values_are_clamped() -> void:
	_write(("{\"version\": 1, \"level\": -5, \"shadows\": null, \"screen_reflections\": \"sí\","
			+ " \"antialiasing\": 40, \"scale_percent\": 3, \"flashes_percent\": 1e30}")
			.to_utf8_buffer())
	var settings: GraphicsSettings = _load()
	assert_equal(settings.level, GraphicsQuality.Level.LOW)
	assert_equal(settings.shadows, GraphicsQuality.Level.LOW, "sin número, el del nivel")
	assert_equal(settings.screen_reflections, false)
	assert_equal(settings.antialiasing, GraphicsQuality.Antialiasing.MSAA_4X)
	assert_equal(settings.scale_percent, 50)
	assert_equal(settings.flashes_percent, 100)


func _settings() -> GraphicsSettings:
	var settings: GraphicsSettings = GraphicsSettings.new()
	settings.path = PATH
	return settings


func _load() -> GraphicsSettings:
	var settings: GraphicsSettings = _settings()
	settings.load_saved()
	return settings


func _write(bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _values(settings: GraphicsSettings) -> Array:
	return [settings.level, settings.shadows, settings.screen_reflections, settings.antialiasing,
			settings.scale_percent, settings.flashes_percent]
