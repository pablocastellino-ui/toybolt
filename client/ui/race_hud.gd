extends CanvasLayer
## Información de carrera (RF-10, RF-11, RF-18; especificación funcional 12.2).

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const PowerupIcon: GDScript = preload("res://ui/powerup_icon.gd")
const Minimap: GDScript = preload("res://ui/minimap.gd")
const MissileWarning: GDScript = preload("res://ui/missile_warning.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")

## Dos segundos en sentido contrario.
const WRONG_WAY_TICKS: int = 120

var _simulation: RaceSimulation
var _options: RaceOptions
var _camera: Camera3D
var _position: Label
var _lap: Label
var _time: Label
var _integrity: ProgressBar
var _integrity_label: Label
var _speed: Label
var _extra: Label
var _charge: ProgressBar
var _icons: Array[PowerupIcon] = []
var _minimap: Minimap
var _warning: MissileWarning
var _banner: Label
var _status: Label
var _banner_left: float = 0.0


func setup(simulation: RaceSimulation, options: RaceOptions, camera: Camera3D) -> void:
	_simulation = simulation
	_options = options
	_camera = camera


func announce(text: String, seconds: float) -> void:
	_banner.text = text
	_banner_left = seconds


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.theme()
	add_child(root)

	var race: VBoxContainer = _panel(root, Control.PRESET_TOP_LEFT)
	_position = UiStyle.label("", 64, UiStyle.ACTION)
	_lap = UiStyle.label("", 32)
	_time = UiStyle.label("", 32)
	for label: Label in [_position, _lap, _time]:
		race.add_child(label)

	var car: VBoxContainer = _panel(root, Control.PRESET_BOTTOM_LEFT)
	_integrity_label = UiStyle.label("", 24)
	car.add_child(_integrity_label)
	_integrity = _bar(car, VehicleState.MAX_INTEGRITY)
	_speed = UiStyle.label("", 40)
	car.add_child(_speed)
	_extra = UiStyle.label("", 24)
	car.add_child(_extra)
	_charge = _bar(car, 1.0)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 16)
	root.add_child(slots)
	for index: int in PowerupSystem.INVENTORY_SIZE:
		var icon: PowerupIcon = PowerupIcon.new()
		slots.add_child(icon)
		_icons.append(icon)
	_anchor(slots, Control.PRESET_BOTTOM_RIGHT)
	var hint: Label = UiStyle.label("E / X: usar", 22)
	hint.add_theme_constant_override("outline_size", 8)
	hint.add_theme_color_override("font_outline_color", UiStyle.INK)
	root.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT,
			Control.PRESET_MODE_MINSIZE, 28)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.offset_top -= 150
	hint.offset_bottom -= 150

	_minimap = Minimap.new()
	_minimap.setup(_simulation, _options)
	root.add_child(_minimap)
	_anchor(_minimap, Control.PRESET_TOP_RIGHT)
	_warning = MissileWarning.new()
	root.add_child(_warning)

	_banner = _center_label(root, 56, 0.2)
	_status = _center_label(root, 36, 0.34)


func refresh(player: VehicleState, delta: float) -> void:
	var config: RaceConfig = _simulation.config
	var state: RaceState = _simulation.state
	var track: TrackDefinition = _simulation.track
	_position.text = "%d.º / %d" % [player.race_position, state.vehicles.size()]
	_lap.text = "Vuelta %d / %d" % [mini(config.laps,
			RaceProgress.laps_completed(player, track) + 1), config.laps]
	var end: int = player.finish_tick if player.is_finished() else state.tick
	var seconds: float = maxi(0, end - config.countdown_ticks) * SimClock.TICK_DELTA
	_time.text = "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
	_integrity.value = player.integrity
	_integrity_label.text = "Integridad %d" % player.integrity
	_speed.text = "%d u/s" % roundi(
			Vector2(player.linear_velocity.x, player.linear_velocity.z).length())
	var air: bool = player.category == VehicleState.Category.AIR
	var tuning: VehicleTuning = config.tuning_for(player.category)
	_charge.visible = not air
	if air:
		_extra.text = "Altura %.0f u" % (player.position.y - track.point_at(player.track_offset).y)
	else:
		var full: bool = player.drift_ticks >= tuning.drift_min_ticks
		_extra.text = "Derrape: turbo listo" if full else "Carga de derrape"
		_charge.value = float(player.drift_ticks) / tuning.drift_full_ticks
	for index: int in _icons.size():
		_icons[index].show_powerup(config.powerups[player.inventory[index]]
				if index < player.inventory.size() else null)
	_minimap.queue_redraw()
	_warning.track_missiles(state, player, _camera)
	_banner_left -= delta
	_banner.visible = _banner_left > 0.0
	if state.phase == RaceState.Phase.COUNTDOWN:
		_banner.visible = true
		_banner.text = str(ceili((config.countdown_ticks - state.tick) * SimClock.TICK_DELTA))
	_status.text = _status_text(player)


func _status_text(player: VehicleState) -> String:
	if player.is_finished():
		return "Esperando al resto.  Enter o A: ver resultados"
	var lines := PackedStringArray()
	if player.wrong_way_ticks > WRONG_WAY_TICKS:
		lines.append("SENTIDO CONTRARIO: da la vuelta")
	if player.checkpoint_missed:
		lines.append("Falta un punto de control")
	if player.slow_ticks > 0:
		lines.append("Pegamento: velocidad reducida")
	if player.turbo_ticks > 0:
		lines.append("TURBO")
	if player.bubble_ticks > 0:
		lines.append("Burbuja activa")
	return "\n".join(lines)


func _panel(root: Control, preset: Control.LayoutPreset) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(UiStyle.INK, 0.72)))
	panel.custom_minimum_size.x = 300.0
	var content := VBoxContainer.new()
	panel.add_child(content)
	root.add_child(panel)
	_anchor(panel, preset)
	return content


# Pegado a una esquina; crece hacia adentro cuando cambia su contenido.
static func _anchor(control: Control, preset: Control.LayoutPreset) -> void:
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 28)
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT]:
		control.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN


static func _bar(parent: Control, maximum: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = maximum
	bar.step = 0.001
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(280, 18)
	bar.add_theme_stylebox_override("background", UiStyle.box(UiStyle.INK.lightened(0.2)))
	bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.CREAM))
	parent.add_child(bar)
	return bar


static func _center_label(root: Control, size: int, height: float) -> Label:
	var label: Label = UiStyle.label("", size)
	label.add_theme_color_override("font_outline_color", UiStyle.INK)
	label.add_theme_constant_override("outline_size", 14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_top = height
	label.anchor_bottom = height
	root.add_child(label)
	return label
