extends CanvasLayer
## Información de carrera (RF-10, RF-11, RF-18; especificación funcional 12.2).

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const PowerupIcon: GDScript = preload("res://ui/powerup_icon.gd")
const DamageMeter: GDScript = preload("res://ui/damage_meter.gd")
const Minimap: GDScript = preload("res://ui/minimap.gd")
const MissileWarning: GDScript = preload("res://ui/missile_warning.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")

## Dos segundos en sentido contrario.
const WRONG_WAY_TICKS: int = 120
const USE_HINT: String = "E / X: usar"
const DASH_HINT: String = "Espacio / A + girar"
## Con un powerup que admite dispararse hacia atrás (RF-17).
const AIM_BACK_HINT: String = "E / X: usar   +Q / LB: atrás"

## El jugador pidió los resultados y se completa la carrera del resto.
var skipping: bool = false

var _source: RaceSource
var _camera: Camera3D
var _position: Label
var _lap: Label
var _time: Label
var _damage: DamageMeter
var _damage_label: Label
var _speed: Label
var _extra: Label
var _charge: ProgressBar
var _icons: Array[PowerupIcon] = []
var _hint: Label
var _minimap: Minimap
var _warning: MissileWarning
var _banner: Label
var _status: Label
var _banner_left: float = 0.0


func setup(source: RaceSource, camera: Camera3D) -> void:
	_source = source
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
	_damage_label = UiStyle.label("", 28)
	car.add_child(_damage_label)
	_damage = DamageMeter.new()
	car.add_child(_damage)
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
	_hint = UiStyle.label(USE_HINT, 22)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.add_theme_color_override("font_outline_color", UiStyle.INK)
	root.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT,
			Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top -= 150
	_hint.offset_bottom -= 150

	_minimap = Minimap.new()
	_minimap.setup(_source)
	root.add_child(_minimap)
	_anchor(_minimap, Control.PRESET_TOP_RIGHT)
	_warning = MissileWarning.new()
	root.add_child(_warning)

	_banner = _center_label(root, 56, 0.2)
	_status = _center_label(root, 36, 0.34)


func refresh(player: VehicleState, delta: float) -> void:
	var config: RaceConfig = _source.config
	var state: RaceState = _source.state
	var track: TrackDefinition = _source.track
	_position.text = "%d.º / %d" % [player.race_position, state.vehicles.size()]
	_lap.text = "Vuelta %d / %d" % [mini(config.laps,
			RaceProgress.laps_completed(player, track) + 1), config.laps]
	var end: int = player.finish_tick if player.is_finished() else state.tick
	var seconds: float = maxi(0, end - config.countdown_ticks) * SimClock.TICK_DELTA
	_time.text = "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
	var damage: float = 1.0 - float(player.integrity) / VehicleState.MAX_INTEGRITY
	_damage.value = damage
	_damage_label.text = "Daño %d %%" % roundi(damage * 100.0)
	_damage_label.add_theme_color_override("font_color",
			DamageMeter.color_at(damage).lerp(UiStyle.CREAM, 0.35))
	_speed.text = "%d u/s" % roundi(
			Vector2(player.linear_velocity.x, player.linear_velocity.z).length())
	var air: bool = player.category == VehicleState.Category.AIR
	var tuning: VehicleTuning = config.tuning_for(player.category)
	_charge.visible = not air
	if player.category == VehicleState.Category.SPACE:
		var dash_ready: bool = player.dash_ticks == 0
		_extra.text = "%s   %s" % [_level_text(player, tuning),
				"Esquiva: " + DASH_HINT if dash_ready else "Esquiva"]
		_charge.value = 1.0 - float(absi(player.dash_ticks)) / tuning.dash_cooldown_ticks
	elif air:
		_extra.text = _level_text(player, tuning)
	else:
		var full: bool = player.drift_ticks >= tuning.drift_min_ticks
		_extra.text = "Derrape: turbo listo" if full else "Carga de derrape"
		_charge.value = float(player.drift_ticks) / tuning.drift_full_ticks
	for index: int in _icons.size():
		_icons[index].show_powerup(config.powerups[player.inventory[index]]
				if index < player.inventory.size() else null)
	# La pista habla del que se usará ahora, el más antiguo.
	_hint.text = AIM_BACK_HINT if not player.inventory.is_empty() \
			and config.powerups[player.inventory[0]].aims_back else USE_HINT
	_minimap.queue_redraw()
	_warning.track_missiles(state, player, _camera)
	_banner_left -= delta
	_banner.visible = _banner_left > 0.0
	if state.phase == RaceState.Phase.COUNTDOWN:
		_banner.visible = true
		_banner.text = str(ceili((config.countdown_ticks - state.tick) * SimClock.TICK_DELTA))
	_status.text = _status_text(player)


func _level_text(player: VehicleState, tuning: VehicleTuning) -> String:
	return "Nivel %d / %d" % [player.flight_level + 1, tuning.flight_levels.size()]


func _status_text(player: VehicleState) -> String:
	if skipping:
		return "Completando la carrera..."
	if player.is_finished():
		return "Esperando al resto." if _source.online \
				else "Esperando al resto.  Enter o A: ver resultados"
	var lines := PackedStringArray()
	if player.wrong_way_ticks > WRONG_WAY_TICKS:
		lines.append("SENTIDO CONTRARIO: da la vuelta")
	if player.checkpoint_missed:
		lines.append("Te desviaste de más: sigue el camino rosa" if player.must_return
				else "Falta un punto de control: sigue el camino rosa")
	if _source.clock_slowed(player):
		lines.append("Reloj de cocina: velocidad reducida")
	elif player.slow_ticks > 0:
		lines.append("%s: velocidad reducida" % ("Pegamento"
				if player.category == VehicleState.Category.GROUND else "Humo"))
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
