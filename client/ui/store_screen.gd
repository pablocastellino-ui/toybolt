extends Control
## Tienda: productos, compra, historial (RF-66) y avisos de reembolso (RF-65).

signal closed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Account: GDScript = preload("res://platform/account.gd")
const ExternalText: GDScript = preload("res://platform/external_text.gd")

const STATUS_NAMES: Dictionary = {
	"created": "Pendiente de pago",
	"authorized": "Autorizada, por completar",
	"paid": "Pagada, por entregar",
	"delivered": "Entregada",
	"refunded": "Reembolsada",
	"cancelled": "Cancelada",
	"failed": "Fallida",
}

var account: Account
var audio: AudioDirector

var _list: VBoxContainer
var _message: Label
var _back: Button
## Botón que tenía el foco: las filas se rehacen con cada cambio.
var _focus_key: String = ""


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 1100.0)
	content.add_child(UiStyle.label("Tienda", 56, UiStyle.ACTION))
	content.add_child(UiStyle.label("Tienda de prueba: no se cobra dinero.", 24,
			UiStyle.SECONDARY))
	_message = UiStyle.label("", 28)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.x = 1000.0
	content.add_child(_message)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 560)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	_back = _button(content, "Volver", "back", _close)
	account.store_changed.connect(_refresh)
	account.changed.connect(_refresh)
	_refresh()
	UiStyle.focus_later(_back)
	account.load_store()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


# Con una compra en curso no se sale: la superposición aparecería en otra pantalla.
func _close() -> void:
	if not account.buying:
		closed.emit()


func _refresh() -> void:
	# Retirada, sigue suscrita hasta el final del fotograma.
	if not is_inside_tree():
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	# Sin foco se conserva la anterior: puede haber varios cambios en el mismo fotograma.
	if focused != null:
		_focus_key = focused.get_meta("key", "") if _list.is_ancestor_of(focused) else ""
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_message.text = account.message
	_message.add_theme_color_override("font_color",
			UiStyle.ERROR if account.message_is_error else UiStyle.OK)
	_message.visible = not account.message.is_empty()
	_back.disabled = account.buying
	_fill()
	_restore_focus.call_deferred()


func _restore_focus() -> void:
	if _focus_key.is_empty() or not is_inside_tree() or account.overlay_active() \
			or get_viewport().gui_get_focus_owner() != null:
		return
	for control: Node in _list.find_children("*", "Button", true, false):
		if control.get_meta("key", "") == _focus_key:
			(control as Button).grab_focus()
			return
	_back.grab_focus()


func _fill() -> void:
	if account.state == Account.State.CONNECTING or account.store_loading \
			and account.products.is_empty():
		_text("Cargando...", UiStyle.SECONDARY)
		return
	var problem: String = account.store_error
	if account.state != Account.State.ONLINE:
		problem = "Sin conexión. " + account.problem
	if not problem.is_empty():
		_text(problem, UiStyle.ERROR)
		if account.state != Account.State.OFF:
			_button(_list, "Reintentar", "retry", account.retry)
		return
	for order: Dictionary in account.pending_notices():
		var id: String = str(order.get("id", ""))
		_text("Reembolso: %s (%s). El artículo se retiró de tu cuenta." % [
				ExternalText.clean(order.get("productName")),
				ExternalText.price(order.get("amountMinor"), order.get("currency"))],
				UiStyle.ERROR)
		_button(_list, "Entendido", "notice:" + id, account.acknowledge.bind(id))
	for product: Dictionary in account.products:
		_product(product)
	_text("Historial de compras", UiStyle.ACTION)
	if account.orders.is_empty():
		_text("Todavía no hiciste compras.", UiStyle.SECONDARY)
	for order: Dictionary in account.orders:
		# Botón sin acción: permite recorrer el historial con teclado o mando.
		var row: Button = _button(_list, "%s  %s  %s: %s" % [
				ExternalText.clean(order.get("createdAt"), 40).left(10),
				ExternalText.clean(order.get("productName")),
				ExternalText.price(order.get("amountMinor"), order.get("currency")),
				STATUS_NAMES.get(order.get("status"), "Desconocido")],
				"order:" + str(order.get("id", "")), Callable())
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 24)


func _product(product: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_list.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	text.add_child(UiStyle.label(ExternalText.clean(product.get("name")), 32))
	var description: Label = UiStyle.label(
			ExternalText.clean(product.get("description"), 160), 22, UiStyle.SECONDARY)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = 560.0
	text.add_child(description)
	row.add_child(UiStyle.label(ExternalText.price(product.get("amountMinor"),
			product.get("currency")), 30, UiStyle.ACTION))
	var id: String = str(product.get("id", ""))
	var owned: bool = product.get("owned") == true
	var button: Button = _button(row, "Ya lo tienes" if owned else "Comprar", "product:" + id,
			Callable() if owned else account.buy.bind(id))
	button.custom_minimum_size.x = 240.0
	button.disabled = owned or account.buying


func _text(value: String, color: Color) -> void:
	var label: Label = UiStyle.label(value, 28, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 1000.0
	_list.add_child(label)


func _button(parent: Control, text: String, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 62)
	button.set_meta("key", key)
	if action.is_valid():
		button.pressed.connect(func() -> void:
			audio.play("click", AudioDirector.INTERFACE)
			action.call())
	parent.add_child(button)
	return button
