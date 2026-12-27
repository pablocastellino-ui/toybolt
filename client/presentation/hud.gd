extends CanvasLayer
## Información de la prueba de manejo.

const HELP: String = """W / S: acelerar / frenar (RT / LT)
A / D: girar (stick izquierdo)
Flechas arriba / abajo: un nivel de vuelo arriba o abajo por pulsación (stick derecho)
Espacio: derrapar y soltar para el turbo en el auto; esquivar en la nave, hacia donde giras (A)
C: mirar atrás (RB)
R (mantener): reaparecer (Y)
Tab: cambiar entre auto, avión y nave"""

var _info: Label
var _charge: ProgressBar
var _charge_label: Label
var _status: Label


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var info_box := VBoxContainer.new()
	info_box.position = Vector2(32, 24)
	root.add_child(info_box)
	_info = _label(40)
	info_box.add_child(_info)
	_charge_label = _label(28)
	info_box.add_child(_charge_label)
	_charge = ProgressBar.new()
	_charge.custom_minimum_size = Vector2(360, 24)
	_charge.show_percentage = false
	_charge.max_value = 1.0
	info_box.add_child(_charge)
	_status = _label(32)
	info_box.add_child(_status)

	var help := _label(22)
	help.text = HELP
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT,
			Control.PRESET_MODE_MINSIZE, 32)
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(help)


func show_state(vehicle: VehicleState, tuning: VehicleTuning, height: float,
		autopilot: bool) -> void:
	var air: bool = vehicle.category == VehicleState.Category.AIR
	var text: String = "Vehículo: %s\nVelocidad: %d u/s" % [
			["auto", "avión", "nave"][vehicle.category],
			roundi(Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z).length())]
	if air:
		text += "\nAltura: %.1f u" % height
	_info.text = text
	_charge.visible = not air
	_charge_label.visible = not air
	# Carga mínima para turbo marcada con texto, no solo con color.
	_charge.value = float(vehicle.drift_ticks) / tuning.drift_full_ticks
	var ready: bool = vehicle.drift_ticks >= tuning.drift_min_ticks
	_charge_label.text = "Derrape: turbo listo" if ready else "Carga de derrape"
	if vehicle.category == VehicleState.Category.SPACE:
		_charge.value = 1.0 - float(absi(vehicle.dash_ticks)) / tuning.dash_cooldown_ticks
		_charge_label.text = "Esquiva lista" if vehicle.dash_ticks == 0 else "Esquiva"
	var status: PackedStringArray = PackedStringArray()
	if vehicle.turbo_ticks > 0:
		status.append("TURBO")
	if vehicle.respawn_ticks > 0:
		status.append("Reapareciendo...")
	if autopilot:
		status.append("Piloto automático")
	_status.text = "\n".join(status)


static func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	return label
