extends "res://tests/base_test.gd"
## Regla de dependencias de client/sim (especificación técnica 4).

const SIM_DIR: String = "res://sim"
const FORBIDDEN: Array[String] = [
	"res://presentation", "res://ui", "res://platform", "res://net", "res://server",
]


func _find_scripts(directory: String) -> PackedStringArray:
	var scripts := PackedStringArray()
	for file: String in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			scripts.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		scripts.append_array(_find_scripts(directory.path_join(child)))
	return scripts


func test_sim_does_not_reference_outer_layers() -> void:
	var scripts: PackedStringArray = _find_scripts(SIM_DIR)
	assert_true(not scripts.is_empty(), "no se encontraron scripts en sim")
	for path: String in scripts:
		var source: String = FileAccess.get_file_as_string(path)
		for forbidden: String in FORBIDDEN:
			assert_true(not source.contains(forbidden), "%s menciona %s" % [path, forbidden])


func test_sim_scripts_are_not_nodes() -> void:
	for path: String in _find_scripts(SIM_DIR):
		var script := load(path) as GDScript
		assert_true(script != null and script.can_instantiate(), "%s no compila" % path)
		if script == null:
			continue
		var base: StringName = script.get_instance_base_type()
		assert_true(
				ClassDB.is_parent_class(base, &"RefCounted"),
				"%s extiende %s; se espera RefCounted o Resource" % [path, base])
