extends SceneTree
## Escribe las licencias de Godot, de sus componentes y de las tipografías, que deben acompañar
## al juego.
## Argumento tras "--": ruta del archivo.


## Nombre y licencia OFL de cada tipografía del juego.
const FONT_LICENSES: Dictionary[String, String] = {
	"Bowlby One": "res://assets/fonts/BowlbyOne-OFL.txt",
	"Barlow Condensed": "res://assets/fonts/BarlowCondensed-OFL.txt",
}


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
	for font: String in FONT_LICENSES:
		var text: String = FileAccess.get_file_as_string(FONT_LICENSES[font])
		if text.is_empty():
			printerr("Falta la licencia de %s" % font)
			quit(1)
			return
		file.store_string("\n---- Tipografía %s ----\n%s\n" % [font, text])
	file.close()
	quit()
