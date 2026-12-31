extends "res://tests/base_test.gd"
## Menú principal: entradas sin función, foco, garaje, cartón, tipografías y flujo.

const Stubs: GDScript = preload("res://tests/platform_stubs.gd")
const Fake: GDScript = preload("res://tests/social_stubs.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Game: GDScript = preload("res://presentation/game.gd")
const MenuScreen: GDScript = preload("res://ui/menu_screen.gd")
const SetupScreen: GDScript = preload("res://ui/setup_screen.gd")
const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


# Cuenta con grupos, todavía sin conectar.
func _account() -> Account:
	var account: Account = Account.new()
	account.setup(Stubs.Platform.new(), Fake.Http.new(), "http://127.0.0.1:5080")
	account.social.settings_path = "user://test_social.json"
	_add(account)
	return account


func _menu(account: Account = null, focus: String = "solo") -> MenuScreen:
	var menu: MenuScreen = MenuScreen.new()
	menu.options = RaceOptions.new()
	menu.audio = _add(AudioDirector.new()) as AudioDirector
	menu.account = account
	menu.focus_entry = focus
	_add(menu)
	await _frames(3)
	return menu


func _focused(menu: MenuScreen) -> Control:
	return menu.get_viewport().gui_get_focus_owner()


func _assert_disabled(menu: MenuScreen, disabled: Array, reason: String) -> void:
	for id: String in menu.buttons:
		var button: Button = menu.buttons[id]
		var off: bool = disabled.has(id)
		assert_equal(button.disabled, off, id)
		assert_equal(button.focus_mode, Control.FOCUS_NONE if off else Control.FOCUS_ALL, id)
		assert_equal(menu.tags[id].visible if menu.tags.has(id) else false, off, "aviso " + id)
		if off and id != "pass" and id != "profile":
			assert_equal(menu.tags[id].text, reason, "aviso " + id)


func test_entries_without_function_are_disabled() -> void:
	var menu: MenuScreen = await _menu()
	_assert_disabled(menu, ["pass", "profile", "store", "friends", "private"], "Próximamente")


func test_group_entries_follow_the_connection() -> void:
	var account: Account = _account()
	var menu: MenuScreen = await _menu(account)
	_assert_disabled(menu, ["pass", "profile", "friends", "private"], "Sin conexión")
	await account.connect_account()
	await _frames(3)
	_assert_disabled(menu, ["pass", "profile"], "")
	menu.buttons["friends"].grab_focus()
	account.state = Account.State.OFFLINE
	account.changed.emit()
	await _frames(3)
	assert_true(_focused(menu) == menu.buttons["solo"], "el foco pasa a Un jugador")


func test_initial_and_returning_focus() -> void:
	var menu: MenuScreen = await _menu()
	assert_true(_focused(menu) == menu.buttons["solo"], "inicial")
	for entry: String in ["online", "garage", "options"]:
		menu = await _menu(null, entry)
		assert_true(_focused(menu) == menu.buttons[entry], entry)
	menu = await _menu(null, "store")
	assert_true(_focused(menu) == menu.buttons["solo"], "entrada desactivada")


func test_garage_changes_the_options() -> void:
	var menu: MenuScreen = await _menu()
	menu.buttons["garage"].pressed.emit()
	await _frames(3)
	assert_true(_focused(menu) == menu.selectors[0], "foco en el garaje")
	menu.selectors[0].move(1)
	menu.selectors[1].move(-1)
	menu.selectors[2].move(2)
	assert_equal(menu.options.category, VehicleState.Category.AIR)
	assert_equal(menu.options.archetype, 3)
	assert_equal(menu.options.paint, 2)
	for selector: Button in menu.selectors:
		assert_true(selector.size.x <= 560.0, "entra en el cartón")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	menu.get_viewport().push_input(cancel)
	await _frames(3)
	assert_true(_focused(menu) == menu.buttons["garage"], "vuelve a Garaje")


func test_invite_panel_appears_only_when_needed() -> void:
	var account: Account = _account()
	await account.connect_account()
	await _frames(3)
	var menu: MenuScreen = await _menu(account)
	var panel: Control = menu.get("_panel")
	assert_true(not panel.visible, "sin nada que atender")
	(account.platform as Stubs.Platform).add_invite("i1", "group:t1")
	await account.poll_invites()
	await _frames(3)
	assert_true(panel.visible, "invitación")
	var accept: Button = panel.call("first_button")
	var private: Button = menu.buttons["private"]
	assert_true(private.get_node(private.focus_neighbor_right) == accept, "derecha")
	var options: Button = menu.buttons["options"]
	options.grab_focus()
	assert_true(options.get_node(options.focus_neighbor_right) == accept, "desde la lista")
	assert_true(accept.get_node(accept.focus_neighbor_left) == options, "izquierda vuelve")


func test_carton_keeps_cream_text_readable() -> void:
	for paint: ToyPalette.Paint in ToyPalette.COLORS:
		var color: Color = ToyPalette.COLORS[paint]
		var carton: Color = MenuScreen.carton_color(color)
		assert_true(MenuScreen.contrast(carton, UiStyle.CREAM) >= 5.0, "cartón %d" % paint)
		assert_true(carton.v <= color.v, "más oscuro %d" % paint)
		assert_near(carton.h, color.h, 0.02, "tono %d" % paint)
		var dim: Color = MenuScreen.faded(carton, MenuScreen.DIM_CONTRAST)
		assert_true(MenuScreen.contrast(dim, carton) >= 3.0, "atenuado %d" % paint)


func test_fonts_cover_spanish() -> void:
	for font: Font in [UiStyle.TITLE_FONT, UiStyle.TEXT_FONT, UiStyle.BOLD_FONT]:
		for character: String in "áéíóúüñÁÉÍÓÚÜÑ¿¡º":
			assert_true(font.has_char(character.unicode_at(0)),
					"%s sin %s" % [font.get_font_name(), character])


func test_menu_leads_to_the_setup_and_back() -> void:
	var game: Game = _add(Game.new()) as Game
	await _frames(3)
	var menu: MenuScreen = game.get("_screen")
	menu.buttons["solo"].pressed.emit()
	await _frames(3)
	var setup: SetupScreen = game.get("_screen")
	assert_true(setup is SetupScreen, "preparación")
	setup.closed.emit()
	await _frames(3)
	menu = game.get("_screen")
	assert_true(menu is MenuScreen and _focused(menu) == menu.buttons["solo"], "vuelve")
	menu.buttons["options"].pressed.emit()
	await _frames(3)
	(game.get("_screen") as Node).emit_signal("closed")
	await _frames(3)
	menu = game.get("_screen")
	assert_true(menu is MenuScreen and _focused(menu) == menu.buttons["options"], "de opciones")


func _selector(setup: SetupScreen, title: String) -> Button:
	for node: Node in setup.find_children("*", "Button", true, false):
		if node.get("title") == title:
			return node as Button
	return null


func _labels(node: Node) -> Array:
	return node.find_children("*", "Button", true, false).map(
			func(button: Node) -> String: return (button as Button).text)


func test_setup_switches_between_race_and_battle() -> void:
	var setup: SetupScreen = SetupScreen.new()
	setup.options = RaceOptions.new()
	setup.options.track_id = "bedroom_2"
	setup.options.bots = 1
	setup.audio = _add(AudioDirector.new()) as AudioDirector
	_add(setup)
	await _frames(3)
	var mode: Button = _selector(setup, "Modo")
	assert_true(mode != null and _selector(setup, "Pista") != null, "selectores")
	assert_true(mode.get_index() < _selector(setup, "Pista").get_index(), "Modo va primero")
	assert_true(_labels(setup).has("Correr"), "botón de carrera")
	mode.call("move", 1)
	assert_true(setup.options.is_battle(), "batalla")
	assert_equal(setup.options.track_id, "bedroom_arena", "arena del mismo ambiente")
	var arena: Button = _selector(setup, "Arena")
	assert_true(arena != null and _selector(setup, "Pista") == null, "la lista es de arenas")
	assert_equal((arena.get("options") as PackedStringArray).size(), 12, "una por ambiente")
	assert_true(_labels(setup).has("Batallar"), "botón de batalla")
	arena.call("move", 1)
	assert_equal(setup.options.track_id, "hospital_arena", "cambia de arena")
	mode.call("move", 1)
	assert_equal(setup.options.track_id, "bedroom_2", "recupera la pista")
	assert_true(_labels(setup).has("Correr"), "vuelve a carrera")
	mode.call("move", 1)
	assert_equal(setup.options.track_id, "hospital_arena", "recupera la arena")
	var bots: Button = _selector(setup, "Bots")
	assert_equal((bots.get("options") as PackedStringArray)[0], "1", "al menos un bot")


func test_battle_options() -> void:
	var options: RaceOptions = RaceOptions.new()
	assert_true(not options.create_config().is_battle(), "carrera por defecto")
	assert_true(options.choose_track("ship_arena"), "arena conocida")
	assert_true(options.is_battle(), "la arena implica batalla")
	var config: RaceConfig = options.create_config()
	assert_true(config.is_battle(), "configuración de batalla")
	assert_equal(config.max_ticks, config.countdown_ticks
			+ SimClock.seconds_to_ticks(RaceConfig.BATTLE_SECONDS), "4 minutos")
	assert_true(options.choose_track("farm"), "pista conocida")
	assert_true(not options.is_battle(), "la pista implica carrera")
	assert_true(not options.choose_track("nada_arena"), "arena desconocida")
	assert_equal(options.track_id, "farm")
