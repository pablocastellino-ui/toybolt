extends SceneTree
## Ejecutor de pruebas: corre los métodos test_* de res://tests/test_*.gd.
## La variable de entorno TEST_ONLY=net,social limita a los archivos cuyo nombre contiene alguno
## de esos textos y TEST_SKIP los excluye; TEST_SHARD=2/6 reparte las pistas (base_test.gd).
## Sirven para repartir las pruebas entre procesos.

const TESTS_DIR: String = "res://tests"


# Un error de ejecución en GDScript solo corta la función: hay que capturarlo
# para que la prueba no pase en silencio.
class ErrorCounter extends Logger:
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


var _errors: ErrorCounter = ErrorCounter.new()
var _run_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	# Las consultas físicas necesitan que el árbol ya haya iniciado.
	await process_frame
	OS.add_logger(_errors)
	for file: String in DirAccess.get_files_at(TESTS_DIR):
		if file.begins_with("test_") and file.ends_with(".gd") and _selected(file):
			await _run_file(file)
	if _run_count == 0:
		_fail("run_tests.gd", "no se encontraron pruebas")
	print("Pruebas: %d, fallos: %d" % [_run_count, _failure_count])
	OS.remove_logger(_errors)
	quit(0 if _failure_count == 0 else 1)


func _selected(file: String) -> bool:
	var only: PackedStringArray = OS.get_environment("TEST_ONLY").split(",", false)
	var skip: PackedStringArray = OS.get_environment("TEST_SKIP").split(",", false)
	return (only.is_empty() or _contains_any(file, only)) and not _contains_any(file, skip)


func _contains_any(file: String, texts: PackedStringArray) -> bool:
	for text: String in texts:
		if file.contains(text):
			return true
	return false


func _run_file(file: String) -> void:
	var script := load(TESTS_DIR.path_join(file)) as GDScript
	if script == null or not script.can_instantiate():
		_fail(file, "el script no carga o no compila")
		return
	var methods: PackedStringArray = PackedStringArray()
	for info: Dictionary in script.get_script_method_list():
		var method: String = info["name"]
		if method.begins_with("test_") and not methods.has(method):
			methods.append(method)
	if methods.is_empty():
		_fail(file, "no define métodos test_*")
	for method: String in methods:
		await _run_method(script, file, method)


func _run_method(script: GDScript, file: String, method: String) -> void:
	_run_count += 1
	var errors_before: int = _errors.count
	var test: RefCounted = script.new()
	if test.has_method("before_each"):
		test.call("before_each")
	# Las pruebas asíncronas se esperan; en las demás, await no hace nada.
	await test.call(method)
	if test.has_method("after_each"):
		test.call("after_each")
	var failures: PackedStringArray = test.get("failures")
	if _errors.count > errors_before:
		failures.append("se registraron errores o advertencias durante la prueba")
	if test.get("assert_count") == 0:
		failures.append("no ejecutó ningún assert")
	if not failures.is_empty():
		_fail("%s::%s" % [file, method], "; ".join(failures))


func _fail(where: String, reason: String) -> void:
	_failure_count += 1
	printerr("FALLO %s: %s" % [where, reason])
