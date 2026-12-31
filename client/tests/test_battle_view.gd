extends "res://tests/base_test.gd"
## Batalla en pantalla: HUD, avisos, cápsulas, eliminación, espectador y resultados. La
## eliminación se arma a mano: las reglas se prueban en test_battle.gd.

const RaceView: GDScript = preload("res://presentation/race_view.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const ResultsScreen: GDScript = preload("res://ui/results_screen.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

var _nodes: Array[Node] = []
var _rows: Array[Dictionary] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	for action: String in ["steer_left", "steer_right"]:
		Input.action_release(action)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	_nodes.append(node)
	return node


func _frames(count: int) -> void:
	for index: int in count:
		await _tree().process_frame


# Sin pasos propios: cada prueba decide el estado.
func _battle(bots: int = 4) -> RaceView:
	var options: RaceOptions = RaceOptions.new()
	options.choose_track("kitchen_arena")
	options.bots = bots
	var view: RaceView = RaceView.new()
	view.options = options
	view.audio = _add(AudioDirector.new()) as AudioDirector
	_add(view)
	view.set_physics_process(false)
	view.source.state.phase = RaceState.Phase.RUNNING
	view.finished.connect(func(rows: Array[Dictionary]) -> void: _rows = rows)
	await _frames(3)
	return view


func _texts(view: Node) -> String:
	return "\n".join(view.find_children("*", "Label", true, false)
			.filter(func(node: Node) -> bool: return (node as Label).is_visible_in_tree())
			.map(func(node: Node) -> String: return (node as Label).text))


func _wreck(view: RaceView, victim: int, author: int) -> void:
	var state: RaceState = view.source.state
	var vehicle: VehicleState = state.vehicles[victim]
	vehicle.eliminated_tick = state.tick
	vehicle.integrity = 0
	vehicle.race_position = Battle.alive(state) + 1
	view._events.handle([RaceEvent.new(state.tick, RaceEvent.Type.WRECKED, victim,
			vehicle.position, 0, author)])


func test_hud_shows_battle_information() -> void:
	var view: RaceView = await _battle()
	var texts: String = _texts(view)
	assert_true(texts.contains("En pie 5 / 5"), texts)
	assert_true(texts.contains("Desarmes 0"), "desarmes")
	assert_true(texts.contains("4:00"), "tiempo restante")
	assert_true(not texts.contains("Vuelta"), "sin vueltas")
	assert_true(view.get("_return_path") == null, "sin camino de regreso")
	var state: RaceState = view.source.state
	state.tick = view.source.config.max_ticks - 300
	_wreck(view, 1, 2)
	await _frames(2)
	texts = _texts(view)
	assert_true(texts.contains("0:05"), "cuenta atrás: " + texts)
	assert_true(texts.contains("En pie 4 / 5"), "en pie")
	assert_true(texts.contains("desarmó al %d" % (view.source.paint_of(1) + 1)), "aviso")
	_wreck(view, 2, view.source.player_id)
	await _frames(2)
	texts = _texts(view)
	assert_true(texts.contains("Desarmaste al %d" % (view.source.paint_of(2) + 1)), texts)
	assert_true(texts.contains("Quedan 3"), "quedan")


func test_eliminated_vehicles_disappear() -> void:
	var view: RaceView = await _battle()
	_wreck(view, 0, 1)
	await _frames(2)
	assert_true(not view._vehicles.views()[0].visible, "no se ve")
	assert_true(view._vehicles.views()[1].visible, "los demás siguen")


func test_eliminated_player_watches_the_others() -> void:
	var view: RaceView = await _battle()
	var state: RaceState = view.source.state
	var player: int = view.source.player_id
	state.tick = view.source.config.countdown_ticks + 60
	_wreck(view, player, 2)
	await _frames(2)
	var texts: String = _texts(view)
	assert_true(texts.contains("Eliminado: puesto 5"), texts)
	assert_true(not texts.contains("Mirando"), "primero se ven los restos")
	assert_true(not view.can_skip(), "todavía no")
	state.tick += RaceView.WRECK_VIEW_TICKS
	await _frames(2)
	assert_equal(view._vehicles.followed_id, 2, "sigue a quien lo desarmó")
	assert_true(_texts(view).contains("Mirando al %d" % (view.source.paint_of(2) + 1)), "texto")
	assert_true(view.can_skip(), "puede ver los resultados")
	Input.action_press("steer_right")
	await _frames(2)
	Input.action_release("steer_right")
	assert_equal(view._vehicles.followed_id, 3, "derecha")
	await _frames(2)
	Input.action_press("steer_left")
	await _frames(2)
	Input.action_release("steer_left")
	assert_equal(view._vehicles.followed_id, 2, "izquierda")
	# El mirado cae: pasa a otro en pie.
	_wreck(view, 2, 0)
	await _frames(2)
	assert_equal(view._vehicles.followed_id, 3, "cambia solo")
	view.skip()
	for index: int in 2000:
		if not _rows.is_empty():
			break
		await _tree().process_frame
	assert_equal(_rows.size(), 5, "resultados")
	assert_true(_rows.all(func(row: Dictionary) -> bool:
		return row.has("kills") and row.has("survived")), "columnas de batalla")


func test_results_of_a_battle() -> void:
	var screen: ResultsScreen = ResultsScreen.new()
	screen.rows = [
		{"position": 1, "paint": 0, "player": true, "vehicle": "Auto", "seconds": -1.0,
				"kills": 3, "survived": -1.0},
		{"position": 2, "paint": 1, "player": false, "vehicle": "Auto", "seconds": -1.0,
				"kills": 0, "survived": 75.5},
	]
	screen.audio = _add(AudioDirector.new()) as AudioDirector
	_add(screen)
	await _frames(2)
	var texts: String = _texts(screen)
	for expected: String in ["Ganaste la batalla", "Desarmes", "Resistió", "En pie", "1:15.50"]:
		assert_true(texts.contains(expected), expected)
	assert_true(not texts.contains("Tiempo"), "sin tiempo de carrera")


func test_capsules_only_have_nodes_while_visible() -> void:
	var view: RaceView = await _battle()
	var state: RaceState = view.source.state
	state.capsule_ticks.fill(-1)
	await _frames(2)
	var props: Node = view._props
	assert_equal((props.get("_active") as Dictionary).size(), 0, "vacantes")
	var appeared: Array[Vector3] = []
	props.capsule_appeared.connect(func(at: Vector3) -> void: appeared.append(at))
	var spot: int = -1
	for index: int in view.source.track.capsules.size():
		if not view.source.track.capsules[index].airborne:
			spot = index
			break
	state.capsule_ticks[spot] = 0
	await _frames(2)
	var active: Dictionary = props.get("_active")
	assert_equal(active.size(), 1, "una visible")
	assert_equal(appeared.size(), 1, "avisa la aparición")
	assert_true((active[spot] as Node3D).visible, "se ve")
	state.capsule_ticks[spot] = 60
	await _frames(2)
	assert_equal((props.get("_active") as Dictionary).size(), 0, "recogida")


func test_winner_sees_the_end_before_the_results() -> void:
	var view: RaceView = await _battle(1)
	var state: RaceState = view.source.state
	state.tick = view.source.config.countdown_ticks + 60
	_wreck(view, 0, view.source.player_id)
	state.vehicles[view.source.player_id].race_position = 1
	state.phase = RaceState.Phase.FINISHED
	view.set_physics_process(true)
	await _tree().physics_frame
	await _frames(3)
	assert_true(_texts(view).contains("¡Ganaste la batalla!"), _texts(view))
	assert_true(_rows.is_empty(), "todavía se ve la arena")
	for index: int in RaceView.BATTLE_END_TICKS + 30:
		if not _rows.is_empty():
			break
		await _tree().physics_frame
		await _tree().process_frame
	assert_equal(_rows.size(), 2, "resultados")
