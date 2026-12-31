extends "res://tests/base_test.gd"
## Controles de teclado y mouse (RF-72): asignaciones, guardado, palanca del mouse, pantalla
## y captura durante la carrera.

const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const MouseStick: GDScript = preload("res://presentation/mouse_stick.gd")
const PlayerInput: GDScript = preload("res://presentation/player_input.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const GraphicsSettings: GDScript = preload("res://presentation/graphics_settings.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const OptionsScreen: GDScript = preload("res://ui/options_screen.gd")
const ControlsScreen: GDScript = preload("res://ui/controls_screen.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")

const PATH: String = "user://test_controls.json"
const SETTINGS_PATH: String = "user://test_controls_options.json"

var _nodes: Array[Node] = []
var _mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func before_each() -> void:
	_mouse_mode = Input.mouse_mode
	_remove_files()


func after_each() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	_tree().paused = false
	for action: String in ControlSettings.ACTIONS:
		Input.action_release(action)
	InputMap.load_from_project_settings()
	if DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE):
		Input.mouse_mode = _mouse_mode
	_remove_files()


func test_defaults_match_the_project() -> void:
	var settings: ControlSettings = ControlSettings.new()
	for action: String in ControlSettings.ACTIONS:
		var codes: Array = [settings.binding(action, 0), settings.binding(action, 1)]
		var expected: Array = _codes(action)
		expected.resize(2)
		assert_equal(codes, expected.map(func(code: Variant) -> int:
			return 0 if code == null else code), action)
	assert_equal(settings.binding("use_powerup", 1), -MOUSE_BUTTON_LEFT)
	assert_equal(settings.binding("drift", 1), -MOUSE_BUTTON_RIGHT)
	assert_equal(settings.binding("look_back", 1), -MOUSE_BUTTON_MIDDLE)
	assert_equal(settings.mouse_mode, ControlSettings.MouseMode.AIR_SPACE)
	assert_equal(settings.action_text("use_powerup"), "E")
	assert_equal(settings.action_text("aim_back"), "Q")
	assert_equal(settings.action_text("drift"), "Espacio")
	assert_equal(settings.slot_text("use_powerup", 1), "Clic izquierdo")
	assert_equal(settings.slot_text("accelerate", 1), "—")
	assert_equal(settings.slot_text("pitch_up", 0), "Flecha arriba")


func test_assign_swap_and_clear() -> void:
	var settings: ControlSettings = ControlSettings.new()
	assert_true(settings.assign("accelerate", 0, KEY_I))
	assert_equal(settings.binding("accelerate", 0), KEY_I)
	assert_true(settings.assign("accelerate", 0, KEY_S), "ya usada por frenar")
	assert_equal(settings.binding("brake", 0), KEY_I, "intercambio")
	assert_true(settings.assign("accelerate", 1, KEY_S), "entre casillas propias")
	assert_equal(settings.binding("accelerate", 0), ControlSettings.EMPTY)
	assert_equal(settings.binding("accelerate", 1), KEY_S)
	assert_true(settings.assign("accelerate", 1, ControlSettings.EMPTY))
	assert_equal(settings.find(KEY_S), [])
	for code: int in [-MOUSE_BUTTON_WHEEL_UP, -MOUSE_BUTTON_WHEEL_DOWN, KEY_ESCAPE]:
		assert_true(not settings.assign("brake", 0, code), "rechaza %d" % code)
	assert_equal(settings.binding("brake", 0), KEY_I)


func test_apply_keeps_the_gamepad() -> void:
	var settings: ControlSettings = ControlSettings.new()
	var before: Array = _joypad("accelerate") + _joypad("steer_left")
	var deadzone: float = InputMap.action_get_deadzone("steer_left")
	settings.assign("accelerate", 0, KEY_I)
	settings.assign("accelerate", 1, -MOUSE_BUTTON_XBUTTON1)
	settings.assign("steer_left", 0, ControlSettings.EMPTY)
	Input.action_press("accelerate")
	settings.apply()
	assert_true(not Input.is_action_pressed("accelerate"), "se suelta")
	assert_equal(_codes("accelerate"), [KEY_I, -MOUSE_BUTTON_XBUTTON1])
	assert_equal(_codes("steer_left"), [])
	assert_equal(_joypad("accelerate") + _joypad("steer_left"), before, "mando")
	assert_equal(InputMap.action_get_deadzone("steer_left"), deadzone, "zona muerta")


func test_save_and_load() -> void:
	var saved: ControlSettings = _settings()
	saved.assign("drift", 0, KEY_SHIFT)
	saved.assign("brake", 0, ControlSettings.EMPTY)
	saved.mouse_mode = ControlSettings.MouseMode.ALL
	saved.sensitivity_percent = 200
	saved.mouse_return = ControlSettings.MouseReturn.FAST
	saved.set_direction("up", "pitch_down")
	saved.set_direction("left", "")
	saved.save()
	saved.save()
	assert_true(not FileAccess.file_exists(PATH + ".tmp"), "queda el temporal")
	assert_equal(_values(_load()), _values(saved))


func test_bad_files_never_break() -> void:
	var defaults: Array = _values(ControlSettings.new())
	for content: String in ["", "{", "[1]", "null", "{\"version\": 9, \"mouse_mode\": 2}",
			"{\"version\": \"1\", \"mouse_mode\": 2}",
			"{\"version\": 1, \"bindings\": 3, \"directions\": [], \"mouse_mode\": 7,"
			+ " \"sensitivity_percent\": 1e30, \"mouse_return\": 0.5}"]:
		_write(content)
		assert_equal(_values(_load()), defaults, content)
	_write("{\"version\": 1, \"bindings\": {\"accelerate\": [83.0, -4], \"brake\": [83, 1e30],"
			+ " \"drift\": [4194305, \"a\"], \"use_powerup\": [32.5, 32]}}")
	var loaded: ControlSettings = _load()
	assert_equal(loaded.binding("accelerate", 0), KEY_S, "del archivo")
	assert_equal(loaded.binding("brake", 0), ControlSettings.EMPTY, "repetida y sin fábrica libre")
	assert_equal(loaded.binding("use_powerup", 1), KEY_SPACE)
	assert_equal(loaded.binding("drift", 0), ControlSettings.EMPTY, "Espacio quedó en otra")
	var seen: Array = []
	for action: String in ControlSettings.ACTIONS:
		for slot: int in 2:
			var code: int = loaded.binding(action, slot)
			assert_true(code == 0 or not seen.has(code), "duplicado %d" % code)
			seen.append(code)


func test_mouse_directions_reach_the_vehicle() -> void:
	var settings: ControlSettings = ControlSettings.new()
	var full: float = MouseStick.FULL_PIXELS * 3.0
	var cases: Array[Array] = [
		[Vector2(-full, 0), -1.0, 0.0], [Vector2(full, 0), 1.0, 0.0],
		[Vector2(0, -full), 0.0, 1.0], [Vector2(0, full), 0.0, -1.0],
	]
	for row: Array in cases:
		var input: VehicleInput = _read(settings, row[0])
		assert_near(input.steer, row[1], 0.001, "giro %s" % row[0])
		assert_near(input.pitch, row[2], 0.001, "altura %s" % row[0])
	settings.set_direction("up", "pitch_down")
	settings.set_direction("down", "pitch_up")
	assert_near(_read(settings, Vector2(0, -full)).pitch, -1.0, 0.001, "invertido")
	settings.set_direction("up", "accelerate")
	settings.set_direction("down", "brake")
	assert_near(_read(settings, Vector2(0, -full)).throttle, 1.0, 0.001, "acelera")
	assert_near(_read(settings, Vector2(0, full)).brake, 1.0, 0.001, "frena")


func test_stick_sensitivity_saturation_and_dead_zone() -> void:
	var settings: ControlSettings = ControlSettings.new()
	var stick: MouseStick = MouseStick.new(settings)
	stick.add_motion(Vector2(175, 0))
	assert_near(stick.offset.x, 0.5, 0.001, "100 %")
	stick.reset()
	settings.sensitivity_percent = 200
	stick.add_motion(Vector2(175, 0))
	assert_near(stick.offset.x, 1.0, 0.001, "200 %")
	stick.add_motion(Vector2(5000, -5000))
	assert_equal(stick.offset, Vector2(1, -1), "tope")
	stick.add_motion(Vector2(-175, 0))
	assert_near(stick.offset.x, 0.0, 0.001, "desde el tope vuelve enseguida")
	stick.reset()
	settings.sensitivity_percent = 100
	stick.add_motion(Vector2(MouseStick.FULL_PIXELS * 0.04, 0))
	assert_equal(stick.strength("steer_right"), 0.0, "zona muerta")


func test_return_does_not_depend_on_the_step() -> void:
	var settings: ControlSettings = ControlSettings.new()
	for mode: int in ControlSettings.MouseReturn.size():
		settings.mouse_return = mode as ControlSettings.MouseReturn
		var coarse: MouseStick = MouseStick.new(settings)
		var fine: MouseStick = MouseStick.new(settings)
		coarse.add_motion(Vector2(350, 0))
		fine.add_motion(Vector2(350, 0))
		coarse.advance(1.0)
		for step: int in 60:
			fine.advance(1.0 / 60.0)
		assert_near(fine.offset.x, coarse.offset.x, 0.001, "retorno %d" % mode)
		assert_near(coarse.offset.x, exp(-MouseStick.RETURN_RATES[mode]), 0.001, "rapidez")


func test_player_input_combines_and_limits() -> void:
	var settings: ControlSettings = ControlSettings.new()
	Input.action_press("steer_right")
	Input.action_press("accelerate", 0.5)
	var input: VehicleInput = _read(settings, Vector2(350, 0))
	assert_equal(input.steer, 1.0, "no pasa de 1")
	assert_near(input.throttle, 0.5, 0.001, "máximo")
	assert_near(_read(settings, Vector2(-350, 0)).steer, 0.0, 0.001, "se suman")
	var source: RaceSource = RaceSource.new()
	source.state = RaceState.new()
	var plain: VehicleInput = PlayerInput.new().read(source, 1.0 / 60.0, 0)
	assert_equal([plain.steer, plain.pitch, plain.brake], [1.0, 0.0, 0.0], "sin palanca")


func test_race_captures_only_while_driving() -> void:
	var controls: ControlSettings = ControlSettings.new()
	var car: RaceView = await _race(VehicleState.Category.GROUND, controls)
	assert_true(not car.wants_mouse(), "autos sin mouse de fábrica")
	assert_true(car.source.mouse_stick == null)
	controls.mouse_mode = ControlSettings.MouseMode.ALL
	await _frames(2)
	assert_true(car.mouse_captured, "todos los vehículos")
	car.free()
	controls.mouse_mode = ControlSettings.MouseMode.AIR_SPACE
	var view: RaceView = await _race(VehicleState.Category.AIR, controls)
	assert_true(view.mouse_captured and view.source.mouse_stick != null, "avión")
	var indicator: Control = view._hud.get("_indicator")
	await _frames(1)
	assert_true(indicator.visible and view.get_viewport().get_visible_rect()
			.encloses(indicator.get_global_rect()), "indicador dentro de la pantalla")
	for icon: Control in view._hud.get("_icons"):
		assert_true(not indicator.get_global_rect().intersects(icon.get_global_rect()),
				"el indicador no tapa el inventario")
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(100, 0)
	view._input(motion)
	assert_true(view.source.mouse_stick.offset.x > 0.0, "recibe el movimiento")
	view._pause.open()
	assert_true(not view.mouse_captured, "en pausa, sin esperar un cuadro")
	assert_true(view.source.mouse_stick == null)
	view._pause.close()
	await _frames(2)
	assert_true(view.mouse_captured, "al reanudar")
	assert_equal(view.source.mouse_stick.offset, Vector2.ZERO, "vacía")
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(not view.mouse_captured, "sin foco")
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(view.mouse_captured)
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.banner = true
	_add(dialog)
	assert_true(view.wants_mouse(), "aviso sin armar")
	dialog.banner = false
	assert_true(not view.wants_mouse(), "diálogo")
	dialog.free()
	var player: VehicleState = view.source.state.vehicles[view.source.player_id]
	player.eliminated_tick = 1
	assert_true(not view.wants_mouse(), "eliminado")
	player.eliminated_tick = -1
	view.options.autopilot = true
	assert_true(not view.wants_mouse(), "piloto automático")
	view.options.autopilot = false
	view.skip()
	assert_true(not view.wants_mouse(), "adelantando")
	view.get_parent().remove_child(view)
	assert_true(not view.mouse_captured, "al salir")


# En línea la carrera sigue bajo el aviso: elegir con el mouse no debe usar el powerup.
func test_clicks_on_a_dialog_do_not_drive() -> void:
	var view: RaceView = await _race(VehicleState.Category.GROUND, ControlSettings.new())
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.banner = true
	dialog.choices = [{"text": "Entrar", "action": Callable()}]
	_add(dialog)
	await _frames(3)
	await _point(dialog.buttons[0].get_global_rect().get_center())
	assert_true(view.source.mouse_on_dialog, "sobre el aviso")
	await _hold_left(true)
	var player_input: PlayerInput = PlayerInput.new()
	assert_true(Input.is_action_pressed("use_powerup"), "el clic llega como acción")
	assert_true(not player_input.read(view.source, 1.0 / 60.0, 0).use_powerup, "no lo usa")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	assert_true(player_input.read(view.source, 1.0 / 60.0, 0).use_powerup, "la tecla sí")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await _hold_left(false)
	dialog.free()
	await _point(Vector2(960, 700))
	assert_true(not view.source.mouse_on_dialog, "fuera del aviso")
	await _hold_left(true)
	assert_true(player_input.read(view.source, 1.0 / 60.0, 0).use_powerup, "fuera sí dispara")
	await _hold_left(false)


func _point(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	_tree().root.push_input(motion, true)
	await _frames(2)


func _hold_left(pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	# Lejos de los botones: aquí solo importa el estado global.
	click.position = Vector2(-10, -10)
	Input.parse_input_event(click)
	Input.flush_buffered_events()


func test_hints_show_the_assigned_keys() -> void:
	var controls: ControlSettings = ControlSettings.new()
	var view: RaceView = await _race(VehicleState.Category.SPACE, controls)
	var hint: Label = view._hud.get("_hint")
	assert_equal(hint.text, "E / X: usar")
	assert_true((view._hud.get("_extra") as Label).text.contains("Espacio / A + girar"))
	controls.assign("use_powerup", 0, KEY_F)
	controls.assign("drift", 0, KEY_SHIFT)
	await _frames(2)
	assert_equal(hint.text, "F / X: usar")
	assert_true((view._hud.get("_extra") as Label).text.contains("Mayús / A + girar"))


func test_screen_captures_keys_and_buttons() -> void:
	var controls: ControlSettings = _settings()
	var screen: ControlsScreen = await _screen(controls)
	var first: Button = screen.slots["accelerate"][0]
	assert_true(_focused(screen) == first, "foco inicial")
	# Enter abre la captura y no se captura a sí mismo.
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, false)
	assert_true(screen.is_capturing(), "esperando")
	assert_equal(first.text, ControlsScreen.WAITING_TEXT)
	await _key(KEY_I, true)
	await _key(KEY_I, false)
	assert_equal(controls.binding("accelerate", 0), KEY_I)
	assert_equal(_codes("accelerate"), [KEY_I], "aplicado")
	assert_equal(_load().binding("accelerate", 0), KEY_I, "guardado")
	# El botón del mouse se asigna, no activa nada y avisa el intercambio.
	first.pressed.emit()
	var closed: Array = [false]
	screen.closed.connect(func() -> void: closed[0] = true)
	await _click(screen.back, MOUSE_BUTTON_LEFT)
	assert_equal(controls.binding("accelerate", 0), -MOUSE_BUTTON_LEFT)
	assert_equal(controls.binding("use_powerup", 1), KEY_I, "intercambio")
	assert_true(screen.message.text.contains("Usar powerup"), screen.message.text)
	assert_true(not closed[0] and not screen.is_capturing(), "no pulsa Volver")
	# La rueda se rechaza y Esc cancela sin cerrar.
	first.pressed.emit()
	await _click(first, MOUSE_BUTTON_WHEEL_UP)
	assert_true(screen.is_capturing(), "rueda")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	assert_true(not screen.is_capturing() and not closed[0], "Esc cancela")
	assert_equal(controls.binding("accelerate", 0), -MOUSE_BUTTON_LEFT)
	first.grab_focus()
	await _key(KEY_DELETE, true)
	await _key(KEY_DELETE, false)
	assert_equal(controls.binding("accelerate", 0), ControlSettings.EMPTY, "Supr vacía")
	await _key(KEY_ESCAPE, true)
	assert_true(closed[0], "Esc fuera de la captura vuelve")


func test_screen_fits_and_returns_to_options() -> void:
	for overlay: bool in [false, true]:
		var options: OptionsScreen = OptionsScreen.new()
		options.settings = GraphicsSettings.new()
		options.settings.path = SETTINGS_PATH
		options.controls = _settings()
		options.audio = _add(AudioDirector.new()) as AudioDirector
		options.overlay = overlay
		_add(options)
		await _frames(3)
		var closed: Array = [false]
		options.closed.connect(func() -> void: closed[0] = true)
		var button: Button = options.get("_controls_button")
		button.pressed.emit()
		await _frames(3)
		var screen: ControlsScreen = options.get("_controls_screen")
		assert_true(screen != null, "abre")
		for panel: Node in screen.find_children("*", "PanelContainer", true, false):
			var rect: Rect2 = (panel as Control).get_global_rect()
			assert_true(rect.size.x <= 1920.0 and rect.size.y <= 1080.0, "cabe: %s" % rect)
		screen.back.grab_focus()
		screen.mode.grab_focus()
		await _key(KEY_ESCAPE, true)
		await _key(KEY_ESCAPE, false)
		assert_true(options.get("_controls_screen") == null and not closed[0], "a Opciones")
		assert_true(options.get_viewport().gui_get_focus_owner() == button, "foco")
		options.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


func _race(category: VehicleState.Category, controls: ControlSettings) -> RaceView:
	var options: RaceOptions = RaceOptions.new()
	options.choose_track("kitchen_arena")
	options.category = category
	options.bots = 1
	var view: RaceView = RaceView.new()
	view.options = options
	view.controls = controls
	view.audio = _add(AudioDirector.new()) as AudioDirector
	_add(view)
	view.set_physics_process(false)
	view.source.state.phase = RaceState.Phase.RUNNING
	await _frames(3)
	return view


func _screen(controls: ControlSettings) -> ControlsScreen:
	var screen: ControlsScreen = ControlsScreen.new()
	screen.settings = controls
	screen.audio = _add(AudioDirector.new()) as AudioDirector
	_add(screen)
	await _frames(3)
	return screen


func _focused(node: Control) -> Control:
	return node.get_viewport().gui_get_focus_owner()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	_tree().root.push_input(event)
	await _frames(1)


# Pulsa y suelta sobre el control.
func _click(control: Control, button: MouseButton) -> void:
	var at: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_tree().root.push_input(event, true)
		await _frames(1)


func _read(controls: ControlSettings, motion: Vector2) -> VehicleInput:
	var source: RaceSource = RaceSource.new()
	source.state = RaceState.new()
	var input: PlayerInput = PlayerInput.new()
	input.mouse_stick = MouseStick.new(controls)
	input.mouse_stick.add_motion(motion)
	return input.read(source, 1.0 / 60.0, 0)


func _codes(action: String) -> Array:
	return InputMap.action_get_events(action).map(ControlSettings.event_code).filter(
			func(code: int) -> bool: return code != 0)


func _joypad(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(event: InputEvent) -> bool:
		return event is InputEventJoypadButton or event is InputEventJoypadMotion)


func _settings() -> ControlSettings:
	var settings: ControlSettings = ControlSettings.new()
	settings.path = PATH
	return settings


func _load() -> ControlSettings:
	var settings: ControlSettings = _settings()
	settings.load_saved()
	return settings


func _write(content: String) -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _values(settings: ControlSettings) -> Array:
	var result: Array = [settings.mouse_mode, settings.sensitivity_percent, settings.mouse_return]
	for action: String in ControlSettings.ACTIONS:
		result.append([settings.binding(action, 0), settings.binding(action, 1)])
	for name: String in ControlSettings.DIRECTIONS:
		result.append(settings.direction(name))
	return result


func _remove_files() -> void:
	for file: String in [PATH, PATH + ".tmp", SETTINGS_PATH, SETTINGS_PATH + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
