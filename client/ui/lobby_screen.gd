extends Control
## Sala de espera: quién está, quién está listo y los lugares que ocuparán bots.

signal ready_changed(value: bool)
signal leave_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const FriendsScreen: GDScript = preload("res://ui/friends_screen.gd")

var audio: AudioDirector
var client: NetClient
## Null sin tienda: no hay botón de invitar.
var account: Account = null
## Servidor al que se invita.
var host: String = ""
var port: int = 0
## Falso mientras se carga la pista.
var track_loaded: bool = false:
	set(value):
		track_loaded = value
		if _ready_button != null:
			_show_ready()

var _title: Label
var _table: GridContainer
var _ready_button: Button
var _wanted: bool = false
var _invite: Button
var _friends: FriendsScreen = null


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 900.0)
	content.add_child(UiStyle.label("Sala", 56, UiStyle.ACTION))
	_title = UiStyle.label("", 26, UiStyle.SECONDARY)
	content.add_child(_title)
	_table = GridContainer.new()
	_table.columns = 3
	_table.add_theme_constant_override("h_separation", 60)
	_table.add_theme_constant_override("v_separation", 6)
	content.add_child(_table)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	content.add_child(buttons)
	_ready_button = Button.new()
	_ready_button.custom_minimum_size = Vector2(380, 70)
	UiStyle.primary(_ready_button)
	_ready_button.pressed.connect(func() -> void:
		if not track_loaded:
			return
		audio.play("click", AudioDirector.INTERFACE)
		_wanted = not _wanted
		ready_changed.emit(_wanted)
		_show_ready())
	buttons.add_child(_ready_button)
	var leave := Button.new()
	leave.text = "Salir"
	leave.custom_minimum_size = Vector2(320, 70)
	leave.pressed.connect(leave_requested.emit)
	buttons.add_child(leave)
	if account != null:
		leave.custom_minimum_size.x = 220.0
		_invite = Button.new()
		_invite.text = "Invitar"
		_invite.custom_minimum_size = Vector2(220, 70)
		_invite.pressed.connect(_open_friends)
		buttons.add_child(_invite)
		account.changed.connect(_show_invite)
		_show_invite()
	_show_ready()
	refresh()
	UiStyle.focus_later(_ready_button)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave_requested.emit()


func refresh() -> void:
	_title.text = "%s, %s. %d participantes; los lugares libres los ocupan bots." % [
			"Pista Cocina" if client.track_id == "kitchen" else "Pista de prueba",
			"aviones" if client.category == VehicleState.Category.AIR else "autos",
			client.participants]
	for child: Node in _table.get_children():
		_table.remove_child(child)
		child.queue_free()
	for text: String in ["Número", "Vehículo", "Estado"]:
		_table.add_child(UiStyle.label(text, 22, UiStyle.SECONDARY))
	for player: Dictionary in client.players:
		var mine: bool = player["id"] == client.my_id
		var color: Color = UiStyle.ACTION if mine else UiStyle.CREAM
		if mine:
			# El servidor manda: tras reconectar puede diferir de lo último pulsado.
			_wanted = player["ready"]
			_show_ready()
		_table.add_child(_number(player["color"]))
		var archetype: String = RaceOptions.RaceSetup.ARCHETYPES[player["archetype"]]
		_table.add_child(UiStyle.label(RaceOptions.ARCHETYPE_NAMES[archetype]
				+ ("  (tú)" if mine else ""), 30, color))
		if not player["connected"]:
			_table.add_child(UiStyle.label("Desconectado", 30, UiStyle.ERROR))
		elif player["ready"]:
			_table.add_child(UiStyle.label("Listo", 30, UiStyle.OK))
		else:
			_table.add_child(UiStyle.label("No listo", 30, UiStyle.SECONDARY))
	for index: int in maxi(0, client.participants - client.players.size()):
		_table.add_child(UiStyle.label("-", 30, UiStyle.SECONDARY))
		_table.add_child(UiStyle.label("Bot", 30, UiStyle.SECONDARY))
		_table.add_child(UiStyle.label("Lugar libre", 30, UiStyle.SECONDARY))


func _show_invite() -> void:
	_invite.visible = account.state == Account.State.ONLINE


# La sala se oculta para que el foco no salga de la lista de amigos.
func _open_friends() -> void:
	audio.play("click", AudioDirector.INTERFACE)
	var hidden: Array[Node] = get_children()
	for child: Node in hidden:
		(child as Control).hide()
	_friends = FriendsScreen.new()
	_friends.account = account
	_friends.audio = audio
	_friends.host = host
	_friends.port = port
	_friends.closed.connect(func() -> void:
		remove_child(_friends)
		_friends.queue_free()
		_friends = null
		for child: Node in hidden:
			(child as Control).show()
		UiStyle.focus_later(_invite))
	add_child(_friends)


func _show_ready() -> void:
	if not track_loaded:
		_ready_button.text = "Cargando pista..."
		return
	_ready_button.text = "No estoy listo" if _wanted else "Listo"


func _number(paint: int) -> Control:
	var panel := PanelContainer.new()
	var color: Color = ToyPalette.COLORS[paint as ToyPalette.Paint]
	var style: StyleBoxFlat = UiStyle.box(color, UiStyle.CREAM, 2)
	style.set_content_margin_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(56, 0)
	var label: Label = UiStyle.label(str(paint + 1), 26,
			UiStyle.INK if color.get_luminance() > 0.45 else UiStyle.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return panel
