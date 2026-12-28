@tool
extends EditorPlugin
## LightmapGI no expone bake() a los scripts: se pulsa el botón del editor. Solo actúa si el
## editor se abre con "-- --bake-track" (tools/bake_track.ps1).

## Sin --track=ID se hornea la Cocina.
const DIR: String = "res://content/tracks/%s/%s_baked"

var _scene_path: String
var _data_path: String


func _enter_tree() -> void:
	var id: String = "kitchen"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--track="):
			id = argument.trim_prefix("--track=")
	# Las pistas temáticas guardan la escena en binario.
	_scene_path = (DIR % [id, id]) + (".scn" if FileAccess.file_exists((DIR % [id, id]) + ".scn")
			else ".tscn")
	_data_path = (DIR % [id, id]) + ".lmbake"
	if OS.get_cmdline_user_args().has("--bake-track"):
		_run.call_deferred()


func _run() -> void:
	await _wait(3.0)
	while EditorInterface.get_resource_filesystem().is_scanning():
		await _wait(0.5)
	EditorInterface.open_scene_from_path(_scene_path)
	await _wait(2.0)
	var scene: Node = EditorInterface.get_edited_scene_root()
	var lightmap := scene.get_node_or_null("LightmapGI") as LightmapGI if scene != null else null
	if lightmap == null:
		_fail("no se pudo abrir la escena")
		return
	EditorInterface.edit_node(lightmap)
	EditorInterface.get_selection().add_node(lightmap)
	await _wait(1.0)
	var button: Button = null
	for node: Node in _descendants(get_tree().root):
		if node is Button and "Bake Lightmaps" in (node as Button).text:
			button = node
	if button == null:
		_fail("no se encontró el botón Bake Lightmaps")
		return
	var before: int = Time.get_ticks_msec()
	button.pressed.emit()
	await _wait(1.0)
	for node: Node in _descendants(get_tree().root):
		var dialog := node as FileDialog
		if dialog != null and dialog.visible:
			dialog.hide()
			dialog.file_selected.emit(_data_path)
	await _wait(2.0)
	if lightmap.light_data == null:
		_fail("el horneado no produjo datos")
		return
	EditorInterface.save_scene()
	print("Horneado listo en %d s" % ((Time.get_ticks_msec() - before) / 1000))
	get_tree().quit(0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _fail(reason: String) -> void:
	printerr("Horneado: %s" % reason)
	get_tree().quit(1)


static func _descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = [node]
	for child: Node in node.get_children(true):
		result.append_array(_descendants(child))
	return result
