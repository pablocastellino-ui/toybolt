extends RefCounted
## Opciones gráficas que elige el jugador (RF-83 y los destellos de RF-75), guardadas en un
## archivo versionado (especificación técnica 9).

const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")

const PATH: String = "user://options.json"
const VERSION: int = 1
const SCALES: Array[int] = [50, 75, 100]
const FLASHES: Array[int] = [0, 50, 100]
const SPEED_EFFECTS: Array[int] = [0, 50, 100]

## Nivel base: de él dependen también la oclusión de contacto y las partículas.
var level: GraphicsQuality.Level = GraphicsQuality.Level.HIGH
var shadows: GraphicsQuality.Level = GraphicsQuality.Level.HIGH
var screen_reflections: bool = true
var antialiasing: GraphicsQuality.Antialiasing = GraphicsQuality.Antialiasing.MSAA_4X
var scale_percent: int = 100
## Intensidad de los destellos; no depende del nivel.
var flashes_percent: int = 100
## Desenfoque, vibración y apertura del campo de visión; no depende del nivel.
var speed_effect_percent: int = 100
## Archivo donde guarda `save`; las pruebas lo cambian.
var path: String = PATH


## Pone los cuatro ajustes en los valores del nivel.
func set_level(value: GraphicsQuality.Level) -> void:
	level = value
	shadows = value
	screen_reflections = GraphicsQuality.SCREEN_REFLECTIONS[value]
	antialiasing = GraphicsQuality.ANTIALIASING[value]
	scale_percent = GraphicsQuality.SCALE_PERCENT[value]


## Si algún ajuste difiere de los del nivel base.
func is_adjusted() -> bool:
	return shadows != level \
			or screen_reflections != GraphicsQuality.SCREEN_REFLECTIONS[level] \
			or antialiasing != GraphicsQuality.ANTIALIASING[level] \
			or scale_percent != GraphicsQuality.SCALE_PERCENT[level]


## Lo que cambia los sombreadores que usa la carrera.
func shader_key() -> Array:
	return [level, screen_reflections, antialiasing, scale_percent]


func reset() -> void:
	set_level(GraphicsQuality.Level.HIGH)
	flashes_percent = 100
	speed_effect_percent = 100


## El ambiente de la pista debe estar ya en el árbol.
func apply(viewport: Viewport) -> void:
	GraphicsQuality.apply_custom(viewport, level, shadows, screen_reflections, antialiasing,
			scale_percent)


## Lee las opciones guardadas. Lo que falte o no sirva queda con su valor por defecto.
func load_saved() -> void:
	reset()
	if not FileAccess.file_exists(path):
		return
	# `JSON.new().parse` y ASCII: un archivo dañado no registra errores.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_bytes(path).get_string_from_ascii()) != OK \
			or not json.data is Dictionary:
		return
	var data: Dictionary = json.data
	if _number(data, "version", 0) != VERSION:
		return
	var last: int = GraphicsQuality.Level.size() - 1
	set_level(clampi(_number(data, "level", level), 0, last) as GraphicsQuality.Level)
	shadows = clampi(_number(data, "shadows", shadows), 0, last) as GraphicsQuality.Level
	screen_reflections = _number(data, "screen_reflections", int(screen_reflections)) > 0
	antialiasing = clampi(_number(data, "antialiasing", antialiasing), 0,
			GraphicsQuality.Antialiasing.size() - 1) as GraphicsQuality.Antialiasing
	scale_percent = _nearest(SCALES, _number(data, "scale_percent", scale_percent))
	flashes_percent = _nearest(FLASHES, _number(data, "flashes_percent", flashes_percent))
	speed_effect_percent = _nearest(SPEED_EFFECTS,
			_number(data, "speed_effect_percent", speed_effect_percent))


## Escribe en un archivo temporal y reemplaza el anterior de una vez.
func save() -> void:
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_warning("No se pudieron guardar las opciones: %s"
				% error_string(FileAccess.get_open_error()))
		return
	var stored: bool = file.store_string(JSON.stringify({
		"version": VERSION,
		"level": level,
		"shadows": shadows,
		"screen_reflections": int(screen_reflections),
		"antialiasing": antialiasing,
		"scale_percent": scale_percent,
		"flashes_percent": flashes_percent,
		"speed_effect_percent": speed_effect_percent,
	}, "\t"))
	file.close()
	var error: Error = DirAccess.rename_absolute(temporary, path) if stored else ERR_FILE_CANT_WRITE
	if error != OK:
		push_warning("No se pudieron guardar las opciones: %s" % error_string(error))
		DirAccess.remove_absolute(temporary)


static func _number(data: Dictionary, key: String, fallback: int) -> int:
	var value: Variant = data.get(key)
	if not (value is float or value is int) or not is_finite(value):
		return fallback
	return int(clampf(value, -1000.0, 1000.0))


static func _nearest(allowed: Array[int], value: int) -> int:
	var result: int = allowed[0]
	for candidate: int in allowed:
		if absi(candidate - value) < absi(result - value):
			result = candidate
	return result
