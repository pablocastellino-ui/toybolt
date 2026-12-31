extends RefCounted
## Controles de teclado y mouse que elige el jugador (RF-72), guardados en un archivo
## versionado (especificación técnica 9). El mando conserva sus asignaciones fijas.
##
## Cada casilla guarda un entero: 0 si está vacía, una tecla física si es positivo o un
## botón del mouse con signo cambiado si es negativo.

enum MouseMode { OFF, AIR_SPACE, ALL }
enum MouseReturn { NONE, SOFT, FAST }

const PATH: String = "user://controls.json"
const VERSION: int = 1
const EMPTY: int = 0
const SLOTS: int = 2
## Acciones reasignables con su nombre visible. `pause` y `ui_*` no se reasignan.
const ACTIONS: Dictionary[String, String] = {
	"accelerate": "Acelerar",
	"brake": "Frenar",
	"steer_left": "Girar a la izquierda",
	"steer_right": "Girar a la derecha",
	"pitch_up": "Subir (vuelo)",
	"pitch_down": "Bajar (vuelo)",
	"drift": "Derrape / esquiva",
	"use_powerup": "Usar powerup",
	"aim_back": "Apuntar atrás (mantener)",
	"look_back": "Mirar atrás",
	"respawn": "Reaparecer (mantener)",
}
## Sin la rueda: no se puede mantener.
const MOUSE_BUTTONS: Array[MouseButton] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT,
		MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
const DIRECTIONS: Array[String] = ["left", "right", "up", "down"]
## Lo que puede hacer cada dirección del mouse; "" es nada.
const MOUSE_TARGETS: Array[String] = ["", "steer_left", "steer_right", "pitch_up",
		"pitch_down", "accelerate", "brake"]
const DEFAULT_DIRECTIONS: Dictionary[String, String] = {
	"left": "steer_left",
	"right": "steer_right",
	"up": "pitch_up",
	"down": "pitch_down",
}
const SENSITIVITIES: Array[int] = [25, 50, 75, 100, 125, 150, 200, 300]
## Nombres en español de las teclas que no dependen de la distribución.
const KEY_NAMES: Dictionary[int, String] = {
	KEY_SPACE: "Espacio",
	KEY_UP: "Flecha arriba",
	KEY_DOWN: "Flecha abajo",
	KEY_LEFT: "Flecha izquierda",
	KEY_RIGHT: "Flecha derecha",
	KEY_SHIFT: "Mayús",
	KEY_CTRL: "Ctrl",
	KEY_ALT: "Alt",
	KEY_META: "Windows",
	KEY_TAB: "Tab",
	KEY_ENTER: "Enter",
	KEY_KP_ENTER: "Enter (numérico)",
	KEY_BACKSPACE: "Retroceso",
	KEY_DELETE: "Supr",
	KEY_INSERT: "Insert",
	KEY_HOME: "Inicio",
	KEY_END: "Fin",
	KEY_PAGEUP: "Re Pág",
	KEY_PAGEDOWN: "Av Pág",
	KEY_CAPSLOCK: "Bloq Mayús",
}
const MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Clic izquierdo",
	MOUSE_BUTTON_RIGHT: "Clic derecho",
	MOUSE_BUTTON_MIDDLE: "Clic central",
	MOUSE_BUTTON_XBUTTON1: "Botón lateral 1",
	MOUSE_BUTTON_XBUTTON2: "Botón lateral 2",
}

var mouse_mode: MouseMode = MouseMode.AIR_SPACE
var sensitivity_percent: int = 100
var mouse_return: MouseReturn = MouseReturn.SOFT
## Archivo donde guarda `save`; las pruebas lo cambian.
var path: String = PATH

var _bindings: Dictionary[String, Array] = {}
var _directions: Dictionary[String, String] = {}


func _init() -> void:
	reset()


## Valores de fábrica: los de project.godot.
static func default_binding(action: String, slot: int) -> int:
	var codes: Array[int] = []
	var setting: Dictionary = ProjectSettings.get_setting("input/" + action, {})
	for event: InputEvent in setting.get("events", []):
		var code: int = event_code(event)
		if code != EMPTY:
			codes.append(code)
	return codes[slot] if slot < codes.size() else EMPTY


## Lo que guardaría una casilla para ese evento; EMPTY si no es de teclado ni de mouse.
static func event_code(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key != null:
		return key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	var button := event as InputEventMouseButton
	if button != null:
		return -button.button_index
	return EMPTY


static func is_allowed(code: int) -> bool:
	if code == EMPTY:
		return true
	if code < 0:
		return MOUSE_BUTTONS.has(-code)
	# Escape queda reservada para la pausa.
	return code <= KEY_CODE_MASK and code != KEY_ESCAPE


func reset() -> void:
	for action: String in ACTIONS:
		_bindings[action] = [default_binding(action, 0), default_binding(action, 1)]
	_directions = DEFAULT_DIRECTIONS.duplicate()
	mouse_mode = MouseMode.AIR_SPACE
	sensitivity_percent = 100
	mouse_return = MouseReturn.SOFT


func binding(action: String, slot: int) -> int:
	return _bindings[action][slot]


## [acción, casilla] que usa esa entrada, o vacío.
func find(code: int) -> Array:
	if code != EMPTY:
		for action: String in ACTIONS:
			var slot: int = _bindings[action].find(code)
			if slot >= 0:
				return [action, slot]
	return []


## Si otra casilla ya usa la entrada, recibe la que tenía esta. Falso si no se admite.
func assign(action: String, slot: int, code: int) -> bool:
	if not is_allowed(code):
		return false
	var other: Array = find(code)
	if not other.is_empty():
		_bindings[other[0]][other[1]] = _bindings[action][slot]
	_bindings[action][slot] = code
	return true


func direction(name: String) -> String:
	return _directions[name]


func set_direction(name: String, action: String) -> void:
	if DIRECTIONS.has(name) and MOUSE_TARGETS.has(action):
		_directions[name] = action


func uses_mouse(category: VehicleState.Category) -> bool:
	return mouse_mode == MouseMode.ALL or (mouse_mode == MouseMode.AIR_SPACE
			and category != VehicleState.Category.GROUND)


## Reescribe en InputMap los eventos de teclado y mouse; los del mando no se tocan.
func apply() -> void:
	for action: String in ACTIONS:
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey or event is InputEventMouseButton:
				InputMap.action_erase_event(action, event)
		for code: int in _bindings[action]:
			if code > 0:
				var key := InputEventKey.new()
				key.device = -1
				key.physical_keycode = code as Key
				InputMap.action_add_event(action, key)
			elif code < 0:
				var button := InputEventMouseButton.new()
				button.device = -1
				button.button_index = -code as MouseButton
				InputMap.action_add_event(action, button)
		if Input.is_action_pressed(action):
			Input.action_release(action)


## Texto legible de una entrada.
static func code_text(code: int) -> String:
	if code == EMPTY:
		return "—"
	if code < 0:
		return MOUSE_NAMES.get(-code, "—")
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return "Num %d" % (code - KEY_KP_0)
	var label: int = 0
	# Sin pantalla no hay distribución de teclado que consultar.
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(code as Key)
	var text: String = OS.get_keycode_string((label if label != 0 else code) as Key)
	return text if not text.is_empty() else "Tecla %d" % code


func slot_text(action: String, slot: int) -> String:
	return code_text(binding(action, slot))


## La entrada principal de la acción, o la alternativa si no tiene.
func action_text(action: String) -> String:
	var code: int = binding(action, 0)
	return code_text(code if code != EMPTY else binding(action, 1))


## Lee los controles guardados. Lo que falte o no sirva queda de fábrica.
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
	if _integer(data.get("version"), -1) != VERSION:
		return
	_load_bindings(data.get("bindings"))
	var mode: int = _integer(data.get("mouse_mode"), -1)
	if mode >= 0 and mode < MouseMode.size():
		mouse_mode = mode as MouseMode
	var back: int = _integer(data.get("mouse_return"), -1)
	if back >= 0 and back < MouseReturn.size():
		mouse_return = back as MouseReturn
	var sensitivity: int = _integer(data.get("sensitivity_percent"), -1)
	if SENSITIVITIES.has(sensitivity):
		sensitivity_percent = sensitivity
	var directions: Variant = data.get("directions")
	if directions is Dictionary:
		for name: String in DIRECTIONS:
			var target: Variant = directions.get(name)
			if target is String:
				set_direction(name, target)


## Escribe en un archivo temporal y reemplaza el anterior de una vez.
func save() -> void:
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_warning("No se pudieron guardar los controles: %s"
				% error_string(FileAccess.get_open_error()))
		return
	var stored: bool = file.store_string(JSON.stringify({
		"version": VERSION,
		"bindings": _bindings,
		"mouse_mode": mouse_mode,
		"directions": _directions,
		"sensitivity_percent": sensitivity_percent,
		"mouse_return": mouse_return,
	}, "\t"))
	file.close()
	var error: Error = DirAccess.rename_absolute(temporary, path) if stored else ERR_FILE_CANT_WRITE
	if error != OK:
		push_warning("No se pudieron guardar los controles: %s" % error_string(error))
		DirAccess.remove_absolute(temporary)


# Primero lo que trae el archivo; después se completa con lo de fábrica que siga libre.
func _load_bindings(saved: Variant) -> void:
	var loaded: Dictionary[String, Array] = {}
	var used: Array[int] = []
	for action: String in ACTIONS:
		loaded[action] = [null, null]
		if not saved is Dictionary or not saved.get(action) is Array:
			continue
		var slots: Array = saved[action]
		for slot: int in mini(SLOTS, slots.size()):
			var code: int = _integer(slots[slot], KEY_ESCAPE)
			if is_allowed(code) and not used.has(code):
				loaded[action][slot] = code
				if code != EMPTY:
					used.append(code)
	for action: String in ACTIONS:
		for slot: int in SLOTS:
			if loaded[action][slot] != null:
				continue
			var code: int = default_binding(action, slot)
			if used.has(code):
				code = EMPTY
			elif code != EMPTY:
				used.append(code)
			loaded[action][slot] = code
	_bindings = loaded


# JSON entrega números con decimales: solo se aceptan enteros finitos y en rango.
static func _integer(value: Variant, fallback: int) -> int:
	if not (value is float or value is int) or not is_finite(value) \
			or absf(value) > float(KEY_CODE_MASK) or float(value) != floorf(value):
		return fallback
	return int(value)
