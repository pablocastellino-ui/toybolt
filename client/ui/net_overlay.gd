extends CanvasLayer
## Estado de la red durante la carrera: indicador discreto y aviso de reconexión.

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

## La pérdida solo se muestra cuando es alta.
const HIGH_LOSS: float = 5.0
const LOSS_WINDOW_SECONDS: float = 3.0

var _indicator: Label
var _panel: CenterContainer
var _message: Label
var _elapsed: float = 0.0
var _received: int = 0
var _lost: int = 0
var _loss: float = 0.0


func _ready() -> void:
	# Por encima del HUD y por debajo del menú.
	layer = 4
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.theme()
	add_child(root)
	_indicator = UiStyle.label("", 22, UiStyle.SECONDARY)
	_indicator.add_theme_color_override("font_outline_color", UiStyle.INK)
	_indicator.add_theme_constant_override("outline_size", 8)
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indicator.anchor_right = 1.0
	_indicator.offset_top = 12.0
	root.add_child(_indicator)
	_panel = CenterContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel",
			UiStyle.box(Color(UiStyle.INK, 0.9), UiStyle.ERROR, 4))
	_panel.add_child(box)
	_message = UiStyle.label("", 40)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_message)
	visible = false
	_panel.visible = false


## racing indica que hay una carrera en pantalla.
func refresh(client: NetClient, racing: bool, delta: float) -> void:
	visible = racing
	if not racing:
		return
	# Con la conexión caída la ventana empieza de nuevo: con pocas muestras engaña.
	_elapsed = _elapsed + delta if client.online else 0.0
	if not client.online:
		_received = client.states_received
		_lost = client.states_lost
		_loss = 0.0
	if _elapsed >= LOSS_WINDOW_SECONDS:
		var received: int = client.states_received - _received
		var lost: int = client.states_lost - _lost
		_loss = 100.0 * lost / maxi(1, received + lost)
		_received = client.states_received
		_lost = client.states_lost
		_elapsed = 0.0
	_panel.visible = not client.online
	_indicator.visible = client.online
	_message.text = "Reconectando... %d s\nTu vehículo lo conduce un bot" \
			% ceili(client.retry_seconds_left())
	var text: String = "Red: %d ms" % roundi(client.rtt_msec)
	if _loss > HIGH_LOSS:
		text += "   Pérdida %d %%" % roundi(_loss)
		_indicator.add_theme_color_override("font_color", UiStyle.ERROR)
	else:
		_indicator.add_theme_color_override("font_color", UiStyle.SECONDARY)
	_indicator.text = text
