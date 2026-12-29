extends PanelContainer
## Cuenta, grupo actual e invitaciones, sobre el menú principal; solo se ve si pide atención.

signal invite_accepted(entry: Dictionary)
## Cambiaron los botones visibles.
signal focus_changed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const Social: GDScript = preload("res://platform/social.gd")
const Realtime: GDScript = preload("res://platform/realtime.gd")

const STATE_NAMES: Array[String] = ["desactivada", "conectando...", "conectada", "sin conexión"]

var account: Account
var audio: AudioDirector
## Botón de la pantalla al que se vuelve con izquierda.
var home: Control

var _status: Label
var _problem: Label
var _retry: Button
var _refund: Label
var _group: Label
var _invite: VBoxContainer
var _invite_text: Label
var _accept: Button
var _reject: Button
var _entry: Dictionary = {}


func _ready() -> void:
	var style: StyleBoxFlat = UiStyle.box(UiStyle.INK, UiStyle.CREAM, 4)
	style.set_content_margin_all(24)
	add_theme_stylebox_override("panel", style)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	add_child(content)
	_status = _label(content, 28, UiStyle.CREAM)
	_problem = _label(content, 22, UiStyle.ERROR)
	_retry = _button(content, "Reintentar", _on_retry)
	_refund = _label(content, 22, UiStyle.ERROR)
	_refund.text = "Hubo un reembolso: míralo en la Tienda."
	_group = _label(content, 22, UiStyle.CREAM)
	# Un integrante por línea: los nombres largos se recortan.
	_group.autowrap_mode = TextServer.AUTOWRAP_OFF
	_group.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_invite = VBoxContainer.new()
	_invite.add_theme_constant_override("separation", 14)
	content.add_child(_invite)
	_invite_text = _label(_invite, 28, UiStyle.ACTION)
	_accept = _button(_invite, "Aceptar", _on_accept)
	UiStyle.primary(_accept)
	_reject = _button(_invite, "Rechazar", func() -> void:
		account.social.reject_invite(_entry))
	_label(_invite, 20, UiStyle.SECONDARY).text = "Desde la lista, pulsa derecha."
	account.changed.connect(_refresh)
	account.store_changed.connect(_refresh)
	account.invites_changed.connect(_refresh)
	if account.social != null:
		account.social.invites_changed.connect(_refresh)
		account.social.group_changed.connect(_refresh)
		account.social.status_changed.connect(_refresh)
	_refresh()


## Primer botón visible, o null.
func first_button() -> Button:
	if _invite.visible:
		return _accept
	return _retry if _retry.visible else null


## Botón de la pantalla al que se vuelve con izquierda.
func set_home(control: Control) -> void:
	home = control
	for button: Button in [_retry, _accept, _reject]:
		button.focus_neighbor_left = button.get_path_to(home)


func _refresh() -> void:
	# Retirada, sigue suscrita hasta el final del fotograma.
	if not is_inside_tree():
		return
	var name: String = account.display_name()
	_status.text = "%s: %s" % [name if not name.is_empty() else "Cuenta",
			STATE_NAMES[account.state]]
	_problem.text = account.problem
	_problem.visible = not account.problem.is_empty()
	var focused: Control = get_viewport().gui_get_focus_owner()
	var inside: bool = focused != null and is_ancestor_of(focused)
	var social: Social = account.social
	var replaced: bool = social != null and social.realtime.status == Realtime.Status.REPLACED
	if replaced:
		_problem.text = "Otra sesión tomó tu lugar en el servidor."
		_problem.visible = true
	_retry.visible = account.state == Account.State.OFFLINE or replaced
	_group.visible = social != null and social.in_group()
	if _group.visible:
		_group.text = _group_text(social)
	_refund.visible = not account.pending_notices().is_empty()
	var pending: Array[Dictionary] = [] if social == null else social.pending_invites()
	_invite.visible = not pending.is_empty()
	if _invite.visible:
		_entry = pending[0]
		_invite_text.text = "%s te invita a su grupo" % _entry["name"]
	visible = _invite.visible or _retry.visible or _problem.visible or _refund.visible
	if inside and not focused.is_visible_in_tree():
		UiStyle.focus_later(home)
	set_home(home)
	# Se encoge si ahora muestra menos.
	reset_size.call_deferred()
	focus_changed.emit()


func _on_accept() -> void:
	invite_accepted.emit(_entry)


func _on_retry() -> void:
	if account.state == Account.State.OFFLINE:
		account.connect_account()
	else:
		account.social.realtime.start()


static func _group_text(social: Social) -> String:
	var lines: PackedStringArray = ["Tu grupo:"]
	for member: Dictionary in social.group["members"]:
		# La marca va delante para que no la corte un nombre largo.
		lines.append(("Líder: " if member["playerId"] == social.group["leaderId"] else "")
				+ member["displayName"])
	return "\n".join(lines)


func _label(parent: Control, size: int, color: Color) -> Label:
	var label: Label = UiStyle.label("", size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 390.0
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 62)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
