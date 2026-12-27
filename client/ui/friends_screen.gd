extends Control
## Amigos del juego y de la tienda, solicitudes y bloqueados. Desde aquí se invita (RF-40).

signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const PlayerMenu: GDScript = preload("res://ui/player_menu.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")
const SocialData: GDScript = preload("res://platform/social_data.gd")

var account: Account
var social: Social
var audio: AudioDirector

var _code: Label
var _field: LineEdit
var _list: VBoxContainer
var _message: Label
var _back: Button


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 1400.0)
	UiStyle.compact(theme)
	content.add_theme_constant_override("separation", 10)
	content.add_child(UiStyle.label("Amigos", 44, UiStyle.ACTION))
	var code_row: HBoxContainer = _row(content)
	_code = UiStyle.label("", 28)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(_code)
	_button(code_row, "Copiar mi código", func() -> void:
		DisplayServer.clipboard_set(social.friend_code()))
	var add_row: HBoxContainer = _row(content)
	_field = LineEdit.new()
	_field.placeholder_text = "Código de amigo"
	_field.max_length = 8
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.text_submitted.connect(func(_text: String) -> void: _add())
	add_row.add_child(_field)
	_button(add_row, "Agregar", _add)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 580.0
	content.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Deja ver el marco del foco.
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	margin.add_child(_list)
	_message = UiStyle.label("", 24, UiStyle.SECONDARY)
	content.add_child(_message)
	_back = _button(content, "Volver", closed.emit)
	social.friends_changed.connect(_refresh)
	social.group_changed.connect(_refresh)
	social.status_changed.connect(_show_message)
	account.friends_changed.connect(_refresh)
	social.clear_message()
	_refresh()
	UiStyle.focus_later(_back)
	social.load_friends()
	social.load_blocks()
	account.load_friends()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _show_message() -> void:
	var text: String = social.message
	if text.is_empty():
		text = "Cargando amigos..." if account.friends_loading else account.friends_message
	_message.text = text
	_message.add_theme_color_override("font_color",
			UiStyle.ERROR if social.message_is_error else UiStyle.SECONDARY)


func _refresh() -> void:
	# Retirada, sigue suscrita hasta el final del fotograma.
	if not is_inside_tree():
		return
	_show_message()
	_code.text = "Tu código: " + social.friend_code()
	# Las filas se rehacen solo si cambian, para no perder el foco.
	var store: Array = account.friends.map(func(friend: PlatformService.Friend) -> String:
		return "%s:%s:%s" % [friend.id, friend.display_name, friend.online])
	var key: String = str([social.incoming, social.friends, social.outgoing, social.blocked,
			store, social.in_group()])
	if _list.get_meta("key", "") == key:
		return
	_list.set_meta("key", key)
	var focused: Control = get_viewport().gui_get_focus_owner()
	var row_key: String = ""
	if focused != null and _list.is_ancestor_of(focused):
		row_key = str(focused.get_meta("key", "?"))
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_section("Solicitudes recibidas", social.incoming, func(person: Dictionary) -> Array:
		return [["Aceptar", social.accept_friend.bind(person["playerId"])],
				["Rechazar", social.remove_friend.bind(person["playerId"])],
				["Bloquear", social.block.bind(person["playerId"])]])
	_section("Amigos del juego", social.friends, _friend_actions)
	_heading("Amigos de la tienda")
	for friend: PlatformService.Friend in account.friends:
		var actions: Array = []
		if social.in_group():
			actions.append(["Invitar", social.invite_store_friend.bind(friend.id)])
		_entry("store:" + friend.id, "%s  ·  %s" % [SocialData.name(friend.display_name),
				"En línea" if friend.online else "Desconectado"], actions)
	if not social.in_group():
		_list.add_child(UiStyle.label("Para invitar, primero crea un grupo.", 22,
				UiStyle.SECONDARY))
	_section("Solicitudes enviadas", social.outgoing, func(person: Dictionary) -> Array:
		return [["Cancelar", social.remove_friend.bind(person["playerId"])]])
	_section("Bloqueados", social.blocked, func(person: Dictionary) -> Array:
		return [["Desbloquear", social.unblock.bind(person["playerId"])]], false)
	if not row_key.is_empty():
		_restore_focus(row_key)


func _friend_actions(person: Dictionary) -> Array:
	var id: String = person["playerId"]
	var actions: Array = []
	if social.in_group():
		actions.append(["Invitar", social.invite_player.bind(id)])
	elif not person["groupId"].is_empty():
		actions.append(["Entrar a su grupo", social.join.bind({"groupId": person["groupId"]})])
	actions.append(["Opciones", func() -> void:
		PlayerMenu.open(self, social, audio, id, person["displayName"],
				[{"text": "Eliminar amigo", "action": social.remove_friend.bind(id)}])])
	return actions


func _section(title: String, people: Array[Dictionary], actions: Callable,
		presence: bool = true) -> void:
	if people.is_empty() and title != "Amigos del juego":
		return
	_heading(title)
	for person: Dictionary in people:
		var text: String = person["displayName"]
		if presence and title == "Amigos del juego":
			text += "  ·  " + ("En línea" if person["online"] else "Desconectado")
		_entry(person["playerId"], text, actions.call(person))
	if people.is_empty():
		_list.add_child(UiStyle.label("Todavía no tienes. Comparte tu código.", 22,
				UiStyle.SECONDARY))


func _heading(text: String) -> void:
	_list.add_child(UiStyle.label(text, 24, UiStyle.SECONDARY))


func _entry(key: String, text: String, actions: Array) -> void:
	var row: HBoxContainer = _row(_list)
	var label: Label = UiStyle.label(text, 28)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	for index: int in actions.size():
		var button: Button = _button(row, actions[index][0], actions[index][1])
		button.custom_minimum_size.x = 190.0
		button.set_meta("key", "%s:%d" % [key, index])


func _restore_focus(key: String) -> void:
	for button: Node in _list.find_children("*", "Button", true, false):
		if button.get_meta("key", "") == key:
			UiStyle.focus_later(button as Button)
			return
	UiStyle.focus_later(_back)


func _add() -> void:
	if await social.add_friend_code(_field.text):
		_field.clear()


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	return row


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 50)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
