extends Control
## Elegir un amigo de la tienda para invitarlo a la carrera (RF-40).

signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const ExternalText: GDScript = preload("res://platform/external_text.gd")
const PlatformService: GDScript = preload("res://platform/platform_service.gd")

var account: Account
var audio: AudioDirector
## Servidor al que se invita.
var host: String = ""
var port: int = 0

var _list: VBoxContainer
var _message: Label
var _back: Button


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 800.0)
	content.add_child(UiStyle.label("Invitar", 56, UiStyle.ACTION))
	_message = UiStyle.label("", 26, UiStyle.SECONDARY)
	content.add_child(_message)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	content.add_child(_list)
	_back = _button(content, "Volver", closed.emit)
	account.friends_changed.connect(_refresh)
	account.friends_message = ""
	_refresh()
	UiStyle.focus_later(_back)
	account.load_friends()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _refresh() -> void:
	_message.text = "Cargando amigos..." if account.friends_loading else account.friends_message
	# Las filas se rehacen solo si cambia la lista, para no perder el foco.
	var key: Array = account.friends.map(func(friend: PlatformService.Friend) -> String:
		return "%s:%s" % [friend.id, friend.online])
	if _list.get_meta("key", []) == key:
		return
	_list.set_meta("key", key)
	var focused: Control = get_viewport().gui_get_focus_owner()
	var had_focus: bool = focused != null and _list.is_ancestor_of(focused)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for friend: PlatformService.Friend in account.friends:
		_button(_list, "Invitar a %s (%s)" % [ExternalText.clean(friend.display_name, 24),
				"en línea" if friend.online else "desconectado"],
				account.send_invite.bind(friend.id, host, port))
	if had_focus:
		UiStyle.focus_later(_back)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 66)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
