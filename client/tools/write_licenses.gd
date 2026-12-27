extends SceneTree
## Escribe las licencias de Godot y de sus componentes, que deben acompañar al juego.
## Argumento tras "--": ruta del archivo.


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var file: FileAccess = null
	if arguments.size() == 1:
		file = FileAccess.open(arguments[0], FileAccess.WRITE)
	if file == null:
		printerr("Se esperaba la ruta de un archivo que se pueda escribir")
		quit(2)
		return
	file.store_string("Este juego usa Godot Engine.\n\n%s\n" % Engine.get_license_text())
	for component: Dictionary in Engine.get_copyright_info():
		file.store_string("\n%s\n" % component["name"])
		for part: Dictionary in component["parts"]:
			for owner: String in part["copyright"]:
				file.store_string("  (c) %s\n" % owner)
			file.store_string("  Licencia: %s\n" % part["license"])
	var licenses: Dictionary = Engine.get_license_info()
	for name: String in licenses:
		file.store_string("\n---- %s ----\n%s\n" % [name, licenses[name]])
	file.close()
	quit()
