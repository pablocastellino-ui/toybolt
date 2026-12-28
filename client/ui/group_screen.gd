extends Control
## El grupo: crear o entrar, integrantes, ajustes de la partida, búsqueda y chat.

signal closed
signal friends_requested
signal invite_accepted(entry: Dictionary)

const TrackRegistry: GDScript = preload("res://content/tracks/track_registry.gd")
const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const Selector: GDScript = preload("res://ui/selector.gd")
const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
const PlayerMenu: GDScript = preload("res://ui/player_menu.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const VehicleModels: GDScript = preload("res://presentation/vehicle_models.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Social: GDScript = preload("res://platform/social.gd")
const SocialData: GDScript = preload("res://platform/social_data.gd")
const Realtime: GDScript = preload("res://platform/realtime.gd")

const ROW_HEIGHT: float = 46.0
const PRIVACY_NAMES: Array[String] = ["Solo invitación", "Amigos", "Código"]
const MODE_NAMES: Array[String] = ["Pública", "Privada"]
## En el orden de SocialData.CATEGORIES y de VehicleState.Category.
const CATEGORY_NAMES: Array[String] = ["Autos", "Aviones", "Naves"]

var social: Social
var options: RaceOptions
var audio: AudioDirector

var _empty: VBoxContainer
var _full: HBoxContainer
var _status: Label
var _retry: Button
var _create: Button
var _code_field: LineEdit
var _empty_invites: VBoxContainer
var _members_title: Label
var _members: Array[Button] = []
var _chat_log: RichTextLabel
var _chat_field: LineEdit
var _chat_toggle: Selector
var _code: Label
var _copy: Button
var _privacy: Selector
var _mode: Selector
var _category: Selector
var _vehicle: Selector
var _track: Selector
var _laps: Selector
var _participants: Selector
var _swatch: ColorRect
var _invitation: Button
var _ready_button: Button
var _start: Button
var _rejoin: Button
var _leave: Button
var _was_in_group: bool = false
var _tick: float = 0.0


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 1640.0)
	UiStyle.compact(theme)
	content.add_theme_constant_override("separation", 10)
	content.add_child(UiStyle.label("Grupo", 44, UiStyle.ACTION))
	_build_empty(content)
	_build_full(content)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 20)
	content.add_child(footer)
	_status = UiStyle.label("", 24, UiStyle.SECONDARY)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	footer.add_child(_status)
	_retry = _button(footer, "Reintentar", social.realtime.start)
	_button(footer, "Amigos e invitar", friends_requested.emit)
	_leave = _button(footer, "Salir del grupo", _ask_leave)
	_button(footer, "Volver", closed.emit)
	social.group_changed.connect(_refresh)
	social.invites_changed.connect(_refresh)
	social.status_changed.connect(_show_status)
	social.chat_changed.connect(_show_chat)
	social.clear_message()
	_was_in_group = social.in_group()
	_refresh()
	_show_chat()
	_focus_home()


func _process(delta: float) -> void:
	# Tiempo de búsqueda y espera por abandonos.
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		_show_status()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# --- Construcción ---

func _build_empty(parent: Control) -> void:
	_empty = VBoxContainer.new()
	_empty.add_theme_constant_override("separation", 14)
	parent.add_child(_empty)
	_empty.add_child(UiStyle.label("Juega con amigos de cualquier tienda.", 28,
			UiStyle.SECONDARY))
	_create = _button(_empty, "Crear grupo", social.create_group)
	UiStyle.primary(_create)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_empty.add_child(row)
	_code_field = LineEdit.new()
	_code_field.placeholder_text = "Código de grupo"
	_code_field.max_length = 6
	_code_field.custom_minimum_size = Vector2(300, ROW_HEIGHT)
	_code_field.text_submitted.connect(func(_text: String) -> void: _join_code())
	row.add_child(_code_field)
	_button(row, "Entrar con código", _join_code)
	_empty_invites = VBoxContainer.new()
	_empty_invites.add_theme_constant_override("separation", 10)
	_empty.add_child(_empty_invites)


func _build_full(parent: Control) -> void:
	_full = HBoxContainer.new()
	_full.add_theme_constant_override("separation", 40)
	parent.add_child(_full)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full.add_child(left)
	_members_title = UiStyle.label("", 24, UiStyle.SECONDARY)
	left.add_child(_members_title)
	for index: int in SocialData.MAX_MEMBERS:
		var button: Button = _button(left, "", _open_member.bind(index))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		_members.append(button)
	_chat_log = RichTextLabel.new()
	# Texto de otros: nunca se interpreta como BBCode.
	_chat_log.bbcode_enabled = false
	_chat_log.scroll_following = true
	_chat_log.focus_mode = Control.FOCUS_NONE
	_chat_log.custom_minimum_size = Vector2(0, 190)
	_chat_log.add_theme_font_size_override("normal_font_size", 22)
	_chat_log.add_theme_color_override("default_color", UiStyle.CREAM)
	_chat_log.add_theme_stylebox_override("normal",
			UiStyle.box(UiStyle.INK.lightened(0.08), UiStyle.SECONDARY, 2))
	left.add_child(_chat_log)
	_chat_field = LineEdit.new()
	_chat_field.placeholder_text = "Mensaje al grupo (Enter para enviar)"
	_chat_field.max_length = SocialData.CHAT_LENGTH
	_chat_field.custom_minimum_size.y = ROW_HEIGHT
	_chat_field.text_submitted.connect(_send_chat)
	left.add_child(_chat_field)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.custom_minimum_size.x = 680.0
	_full.add_child(right)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 16)
	right.add_child(code_row)
	_code = UiStyle.label("", 30, UiStyle.ACTION)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(_code)
	_copy = _button(code_row, "Copiar código", func() -> void:
		DisplayServer.clipboard_set(social.group.get("code", "")))
	_privacy = _selector(right, "Privacidad", PRIVACY_NAMES, func(index: int) -> void:
		social.update_settings({"privacy": SocialData.PRIVACIES[index]}))
	_mode = _selector(right, "Partida", MODE_NAMES, func(index: int) -> void:
		social.update_settings({"mode": SocialData.MODES[index]}))
	_category = _selector(right, "Categoría", CATEGORY_NAMES, func(index: int) -> void:
		social.update_settings({"category": SocialData.CATEGORIES[index]}))
	_track = _selector(right, "Pista", TrackRegistry.titles(), func(index: int) -> void:
		social.update_settings({"track": SocialData.TRACKS[index]}))
	_laps = _selector(right, "Vueltas", range(1, 11).map(_text), func(index: int) -> void:
		social.update_settings({"laps": index + 1}))
	_participants = _selector(right, "Participantes", range(2, RaceConfig.MAX_PARTICIPANTS + 1).map(_text),
			func(index: int) -> void: social.update_settings({"participants": index + 2}))
	_vehicle = _selector(right, "Vehículo", VehicleModels.labels(VehicleState.Category.GROUND),
			func(index: int) -> void: options.archetype = index)
	_vehicle.show_index(options.archetype)
	var colors: Array = range(NetProtocol.COLOR_COUNT).map(func(value: int) -> String:
		return "%s, n.º %d" % [RaceOptions.COLOR_NAMES[value], value + 1])
	_selector(right, "Color", colors, func(index: int) -> void:
		options.paint = index
		_show_color()).show_index(options.paint)
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(0, 10)
	right.add_child(_swatch)
	_show_color()
	_chat_toggle = _selector(right, "Chat", ["Desactivado", "Activado"],
			func(index: int) -> void: social.set_chat_enabled(index == 1))
	_invitation = _button(right, "", _show_invitation)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	right.add_child(row)
	_ready_button = _button(row, "Listo", func() -> void:
		social.set_ready(not social.member(social.my_id()).get("ready", false)))
	_ready_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start = _button(row, "", func() -> void:
		if social.searching():
			social.cancel_search()
		elif social.is_leader() and social.cooldown_seconds() == 0:
			social.start_search())
	_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.primary(_start)
	_rejoin = _button(right, "Volver a la carrera", social.rejoin_match)


# --- Estado ---

func _refresh() -> void:
	# Retirada, sigue suscrita hasta el final del fotograma.
	if not is_inside_tree():
		return
	var grouped: bool = social.in_group()
	_empty.visible = not grouped
	_full.visible = grouped
	_leave.visible = grouped
	_show_invites()
	if grouped:
		_show_group()
	_show_status()
	if grouped != _was_in_group:
		_was_in_group = grouped
		_focus_home()


func _show_group() -> void:
	var group: Dictionary = social.group
	var members: Array = group["members"]
	_members_title.text = "Integrantes: %d de %d" % [members.size(), SocialData.MAX_MEMBERS]
	for index: int in _members.size():
		_members[index].visible = index < members.size()
		if index >= members.size():
			continue
		var member: Dictionary = members[index]
		var mine: bool = member["playerId"] == social.my_id()
		var parts: PackedStringArray = [member["displayName"] + ("  (tú)" if mine else "")]
		if member["playerId"] == group["leaderId"]:
			parts.append("Líder")
		if member["racing"]:
			parts.append("En carrera")
		elif not member["online"]:
			parts.append("Desconectado")
		else:
			parts.append("Listo" if member["ready"] else "No listo")
		if social.muted.has(member["playerId"]):
			parts.append("Silenciado")
		_members[index].text = "  ·  ".join(parts)
		_members[index].add_theme_color_override("font_color",
				UiStyle.ACTION if mine else UiStyle.CREAM)
	var code: String = group["code"]
	_code.text = "Código: " + code if not code.is_empty() else "Sin código (privacidad)"
	_copy.disabled = code.is_empty()
	var editable: bool = social.is_leader() \
			and (group["status"] == "menu" or group["status"] == "racing")
	var private: bool = group["mode"] == "private"
	_privacy.show_index(SocialData.PRIVACIES.find(group["privacy"]))
	_mode.show_index(SocialData.MODES.find(group["mode"]))
	_category.show_index(SocialData.CATEGORIES.find(group["category"]))
	_vehicle.options = PackedStringArray(VehicleModels.labels(
			maxi(SocialData.CATEGORIES.find(group["category"]), 0) as VehicleState.Category))
	_vehicle.show_index(options.archetype)
	_track.show_index(SocialData.TRACKS.find(group["track"]))
	_laps.show_index(group["laps"] - 1)
	_participants.show_index(group["participants"] - 2)
	for selector: Selector in [_privacy, _mode, _category]:
		selector.disabled = not editable or group["status"] == "racing"
	# En pública, pista, vueltas y participantes son fijos.
	for selector: Selector in [_track, _laps, _participants]:
		selector.disabled = not editable or not private or group["status"] == "racing"
	var me: Dictionary = social.member(social.my_id())
	_ready_button.text = "No estoy listo" if me.get("ready", false) else "Listo"
	_ready_button.disabled = social.searching() or group["status"] == "starting"
	_rejoin.visible = me.get("racing", false)
	_chat_toggle.show_index(int(social.chat_enabled))


func _show_status() -> void:
	var text: String = social.message
	var color: Color = UiStyle.ERROR if social.message_is_error else UiStyle.OK
	if social.in_group():
		var status: String = social.group["status"]
		var cooldown: int = social.cooldown_seconds()
		_start.disabled = false
		if status == "searching":
			_start.text = "Cancelar búsqueda (%s)" % Social.clock(social.search_seconds())
			if text.is_empty():
				text = "Buscando carrera..."
				color = UiStyle.CREAM
		elif status == "starting":
			_start.text = "Preparando..."
			_start.disabled = true
		elif not social.is_leader():
			_start.text = "Espera al líder"
			_start.disabled = true
		elif cooldown > 0:
			_start.text = "Espera %s" % Social.clock(cooldown)
			_start.disabled = true
		else:
			_start.text = "Buscar carrera" if social.group["mode"] == "public" else "Empezar"
		if cooldown > 0:
			text = "Abandonaste carreras: podrás buscar en %s." % Social.clock(cooldown)
			color = UiStyle.ERROR
	var connection: Realtime.Status = social.realtime.status
	_retry.visible = connection == Realtime.Status.REPLACED
	if connection == Realtime.Status.REPLACED:
		text = "Otra sesión tomó tu lugar en el servidor."
		color = UiStyle.ERROR
	elif connection == Realtime.Status.WAITING and text.is_empty():
		text = "Sin conexión con el servidor. Reintentando..."
		color = UiStyle.ERROR
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _show_invites() -> void:
	var pending: Array[Dictionary] = social.pending_invites()
	_invitation.visible = not pending.is_empty()
	if not pending.is_empty():
		_invitation.text = "Invitación de %s (%d)" % [pending[0]["name"], pending.size()]
	var key: Array = pending.map(func(entry: Dictionary) -> String:
		return "%s:%s" % [entry["source"], entry["id"]])
	if _empty_invites.get_meta("key", []) == key:
		return
	_empty_invites.set_meta("key", key)
	var focused: Control = get_viewport().gui_get_focus_owner()
	var had_focus: bool = focused != null and _empty_invites.is_ancestor_of(focused)
	for child: Node in _empty_invites.get_children():
		_empty_invites.remove_child(child)
		child.queue_free()
	for entry: Dictionary in pending.slice(0, 3):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		_empty_invites.add_child(row)
		var label: Label = UiStyle.label("%s te invita a su grupo" % entry["name"], 28,
				UiStyle.ACTION)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_button(row, "Aceptar", invite_accepted.emit.bind(entry))
		_button(row, "Rechazar", social.reject_invite.bind(entry))
	if had_focus:
		UiStyle.focus_later(_create)


func _show_chat() -> void:
	var lines: PackedStringArray = []
	for entry: Dictionary in social.chat:
		lines.append("%s: %s" % [entry["name"], entry["text"]])
	_chat_log.text = "\n".join(lines) if social.chat_enabled else "Chat desactivado."
	_chat_field.editable = social.chat_enabled
	_chat_toggle.show_index(int(social.chat_enabled))


func _show_color() -> void:
	_swatch.color = ToyPalette.COLORS[options.paint as ToyPalette.Paint]


# --- Acciones ---

func _join_code() -> void:
	social.join_code(_code_field.text)


func _send_chat(text: String) -> void:
	# Con el límite alcanzado se conserva lo escrito.
	if await social.send_chat(text) and _chat_field.text == text:
		_chat_field.clear()


func _open_member(index: int) -> void:
	var members: Array = social.group.get("members", [])
	if index >= members.size() or members[index]["playerId"] == social.my_id():
		return
	var id: String = members[index]["playerId"]
	var extra: Array[Dictionary] = []
	if social.is_leader():
		extra.append({"text": "Hacer líder", "action": social.make_leader.bind(id)})
		extra.append({"text": "Expulsar", "action": social.kick.bind(id)})
	PlayerMenu.open(self, social, audio, id, members[index]["displayName"], extra)


func _show_invitation() -> void:
	var pending: Array[Dictionary] = social.pending_invites()
	if pending.is_empty():
		return
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.title = "Invitación"
	dialog.message = "%s te invita a su grupo." % pending[0]["name"]
	dialog.audio = audio
	dialog.cancel = func() -> void: pass
	dialog.choices = [
		{"text": "Aceptar", "primary": true, "action": invite_accepted.emit.bind(pending[0])},
		{"text": "Rechazar", "action": social.reject_invite.bind(pending[0])},
		{"text": "Después", "action": Callable()},
	]
	add_child(dialog)


func _ask_leave() -> void:
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.title = "¿Salir del grupo?"
	dialog.audio = audio
	dialog.cancel = func() -> void: pass
	dialog.choices = [
		{"text": "Quedarme", "primary": true, "action": Callable()},
		{"text": "Salir del grupo", "action": social.leave_group},
	]
	add_child(dialog)


func _focus_home() -> void:
	if social.in_group():
		UiStyle.focus_later(_ready_button)
	else:
		UiStyle.focus_later(_create)


static func _text(value: int) -> String:
	return str(value)


func _selector(parent: Control, title: String, values: Array, assign: Callable) -> Selector:
	var selector: Selector = Selector.new()
	selector.title = title
	selector.options = PackedStringArray(values)
	selector.changed.connect(func(index: int) -> void:
		audio.play("click", AudioDirector.INTERFACE)
		assign.call(index))
	parent.add_child(selector)
	selector.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	return selector


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		action.call())
	parent.add_child(button)
	return button
