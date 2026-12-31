extends CanvasLayer
## Información de carrera (RF-10, RF-11, RF-18; especificación funcional 12.2) y de batalla
## (RF-108).

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const PowerupIcon: GDScript = preload("res://ui/powerup_icon.gd")
const DamageMeter: GDScript = preload("res://ui/damage_meter.gd")
const Minimap: GDScript = preload("res://ui/minimap.gd")
const MissileWarning: GDScript = preload("res://ui/missile_warning.gd")
const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const ControlSettings: GDScript = preload("res://presentation/control_settings.gd")
const MouseStick: GDScript = preload("res://presentation/mouse_stick.gd")
const MouseIndicator: GDScript = preload("res://ui/mouse_indicator.gd")

## Dos segundos en sentido contrario.
const WRONG_WAY_TICKS: int = 120
## Las pistas llevan la tecla asignada; la parte del mando es fija.
const USE_HINT: String = "%s / X: usar"
const DASH_HINT: String = "%s / A + girar"
## Con un powerup que admite dispararse hacia atrás (RF-17).
const AIM_BACK_HINT: String = "%s / X: usar   +%s / LB: atrás"
## Segundos finales de una batalla que se destacan.
const LAST_SECONDS: int = 10
const FEED_SECONDS: float = 3.5
const FEED_LINES: int = 3
## Altura de los avisos de estado; mirando a otro, abajo para no tapar la acción.
const STATUS_HEIGHT: float = 0.34
const SPECTATOR_HEIGHT: float = 0.84
## Del borde derecho a la palanca del mouse: el inventario y su margen.
const INDICATOR_RIGHT: float = 322.0

## Para mostrar las teclas asignadas; la carrera pasa los del jugador.
var controls: ControlSettings = null
## El jugador pidió los resultados y se completa la carrera del resto.
var skipping: bool = false
## Batalla: a quién mira el jugador eliminado; -1 mientras sigue al suyo.
var watched_id: int = -1:
	set(value):
		watched_id = value
		if _minimap != null:
			_minimap.watched_id = value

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
## Barra vertical de la altura de vuelo.
var _altitude: ProgressBar
var _icons: Array[PowerupIcon] = []
var _hint: Label
var _indicator: MouseIndicator
var _minimap: Minimap
var _warning: MissileWarning
var _banner: Label
var _status: Label
var _banner_left: float = 0.0
var _battle: bool = false
## Daño, velocidad e inventario: se ocultan al quedar eliminado.
var _own: Array[Control] = []
var _feed: Label
## Avisos al costado, el más nuevo al final, con lo que le queda a cada uno.
var _news: Array[String] = []
var _news_left: Array[float] = []


func setup(source: RaceSource, camera: Camera3D) -> void:
	_source = source
	_camera = camera


func announce(text: String, seconds: float) -> void:
	_banner.text = text
	_banner_left = seconds


## Palanca del mouse a mostrar junto al inventario; null la oculta.
func show_stick(stick: MouseStick) -> void:
	_indicator.stick = stick


## Línea breve bajo el plano: lo que pasa entre los demás.
func feed(text: String) -> void:
	_news.append(text)
	_news_left.append(FEED_SECONDS)
	if _news.size() > FEED_LINES:
		_news.pop_front()
		_news_left.pop_front()


func _ready() -> void:
	_battle = _source.config.is_battle()
	if controls == null:
		controls = ControlSettings.new()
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	car.add_child(row)
	_altitude = _bar(row, 1.0)
	_altitude.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_altitude.custom_minimum_size = Vector2(8, 56)
	# Sin los márgenes de las cajas del tema, que la engordan hasta parecer un botón.
	for part: Array in [[&"background", Color(UiStyle.CREAM, 0.22)], [&"fill", UiStyle.CREAM]]:
		var style := StyleBoxFlat.new()
		style.bg_color = part[1]
		style.set_corner_radius_all(3)
		_altitude.add_theme_stylebox_override(part[0], style)
	_extra = UiStyle.label("", 24)
	row.add_child(_extra)
	_charge = _bar(car, 1.0)
	_own.append(car.get_parent() as Control)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 16)
	root.add_child(slots)
	for index: int in PowerupSystem.INVENTORY_SIZE:
		var icon: PowerupIcon = PowerupIcon.new()
		slots.add_child(icon)
		_icons.append(icon)
	_anchor(slots, Control.PRESET_BOTTOM_RIGHT)
	_hint = UiStyle.label(USE_HINT % controls.action_text("use_powerup"), 22)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.add_theme_color_override("font_outline_color", UiStyle.INK)
	root.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT,
			Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top -= 150
	_hint.offset_bottom -= 150
	_own.append_array([slots, _hint])
	_indicator = MouseIndicator.new()
	root.add_child(_indicator)
	# A la izquierda del inventario: en el centro taparía el vehículo propio.
	_indicator.anchor_left = 1.0
	_indicator.anchor_right = 1.0
	_indicator.anchor_top = 1.0
	_indicator.anchor_bottom = 1.0
	_indicator.offset_left = -INDICATOR_RIGHT - MouseIndicator.SIDE
	_indicator.offset_right = -INDICATOR_RIGHT
	_indicator.offset_top = -MouseIndicator.SIDE - 28.0
	_indicator.offset_bottom = -28.0

	_minimap = Minimap.new()
	_minimap.setup(_source)
	root.add_child(_minimap)
	_anchor(_minimap, Control.PRESET_TOP_RIGHT)
	_warning = MissileWarning.new()
	root.add_child(_warning)

	_banner = _center_label(root, 56, 0.2)
	_status = _center_label(root, 36, STATUS_HEIGHT)

	_feed = UiStyle.label("", 30)
	_feed.add_theme_constant_override("outline_size", 10)
	_feed.add_theme_color_override("font_outline_color", UiStyle.INK)
	_feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_feed)
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,
			Control.PRESET_MODE_MINSIZE, 28)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.offset_top = Minimap.MAP_SIZE.y + 44.0
	_feed.offset_bottom = _feed.offset_top


func refresh(player: VehicleState, delta: float) -> void:
	var config: RaceConfig = _source.config
	var state: RaceState = _source.state
	if _battle:
		_show_battle(player)
	else:
		_show_race(player)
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
	_altitude.visible = player.category != VehicleState.Category.GROUND
	if _altitude.visible:
		_altitude.min_value = tuning.min_height
		_altitude.max_value = tuning.max_height
		_altitude.value = player.flight_height
	if player.category == VehicleState.Category.SPACE:
		var dash_ready: bool = player.dash_ticks == 0
		_extra.text = "%s   %s" % [_height_text(player),
				"Esquiva: " + DASH_HINT % controls.action_text("drift") if dash_ready else "Esquiva"]
		_charge.value = 1.0 - float(absi(player.dash_ticks)) / tuning.dash_cooldown_ticks
	elif air:
		_extra.text = _height_text(player)
	else:
		var full: bool = player.drift_ticks >= tuning.drift_min_ticks
		_extra.text = "Derrape: turbo listo" if full else "Carga de derrape"
		_charge.value = float(player.drift_ticks) / tuning.drift_full_ticks
	for index: int in _icons.size():
		_icons[index].show_powerup(config.powerups[player.inventory[index]]
				if index < player.inventory.size() else null)
	# La pista habla del que se usará ahora, el más antiguo.
	var use: String = controls.action_text("use_powerup")
	_hint.text = AIM_BACK_HINT % [use, controls.action_text("aim_back")] \
			if not player.inventory.is_empty() \
			and config.powerups[player.inventory[0]].aims_back else USE_HINT % use
	_indicator.queue_redraw()
	_minimap.queue_redraw()
	var out: bool = player.is_eliminated()
	for control: Control in _own:
		control.visible = not out
	_warning.visible = not out
	if not out:
		_warning.track_missiles(state, player, _camera)
	_update_feed(delta)
	_banner_left -= delta
	_banner.visible = _banner_left > 0.0
	if state.phase == RaceState.Phase.COUNTDOWN:
		_banner.visible = true
		_banner.text = str(ceili((config.countdown_ticks - state.tick) * SimClock.TICK_DELTA))
	_status.text = _status_text(player)
	_status.anchor_top = SPECTATOR_HEIGHT if out else STATUS_HEIGHT
	_status.anchor_bottom = _status.anchor_top


func _show_race(player: VehicleState) -> void:
	var config: RaceConfig = _source.config
	var state: RaceState = _source.state
	_position.text = "%d.º / %d" % [player.race_position, state.vehicles.size()]
	_lap.text = "Vuelta %d / %d" % [mini(config.laps,
			RaceProgress.laps_completed(player, _source.track) + 1), config.laps]
	var end: int = player.finish_tick if player.is_finished() else state.tick
	var seconds: float = maxi(0, end - config.countdown_ticks) * SimClock.TICK_DELTA
	_time.text = "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


# Vehículos en pie, desarmes y cuenta atrás, con los últimos segundos destacados.
func _show_battle(player: VehicleState) -> void:
	var config: RaceConfig = _source.config
	var state: RaceState = _source.state
	_position.add_theme_font_size_override("font_size", 48)
	_position.text = "En pie %d / %d" % [Battle.alive(state), state.vehicles.size()]
	_lap.text = "Desarmes %d" % player.kills
	var left: int = mini(config.max_ticks - state.tick, config.max_ticks - config.countdown_ticks)
	var seconds: int = ceili(maxi(0, left) * SimClock.TICK_DELTA)
	_time.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var last: bool = seconds <= LAST_SECONDS
	_time.add_theme_font_size_override("font_size", 56 if last else 32)
	_time.add_theme_color_override("font_color", UiStyle.ACTION if last else UiStyle.CREAM)


func _update_feed(delta: float) -> void:
	for index: int in range(_news.size() - 1, -1, -1):
		_news_left[index] -= delta
		if _news_left[index] <= 0.0:
			_news.remove_at(index)
			_news_left.remove_at(index)
	_feed.text = "\n".join(_news)


func _height_text(player: VehicleState) -> String:
	return "Altura %d u" % roundi(player.flight_height)


func _status_text(player: VehicleState) -> String:
	if skipping:
		return "Completando la %s..." % ("batalla" if _battle else "carrera")
	if player.is_eliminated():
		return "" if watched_id < 0 else (
				"Mirando al %d\nIzquierda / derecha: cambiar   Enter o A: ver resultados"
				% (_source.paint_of(watched_id) + 1))
	if player.is_finished():
		return "Esperando al resto." if _source.online \
				else "Esperando al resto.  Enter o A: ver resultados"
	var lines := PackedStringArray()
	if not _battle and player.wrong_way_ticks > WRONG_WAY_TICKS:
		lines.append("SENTIDO CONTRARIO: da la vuelta")
	if not _battle and player.checkpoint_missed:
		lines.append("Te desviaste de más: sigue el camino rosa" if player.must_return
				else "Falta un punto de control: sigue el camino rosa")
	if _source.emp_slowed(player):
		lines.append("Pulso electromagnético: velocidad reducida")
	elif player.slow_ticks > 0:
		lines.append("%s: velocidad reducida" % ("Napalm"
				if player.category == VehicleState.Category.GROUND else "Humo"))
	if player.turbo_ticks > 0:
		lines.append("TURBO")
	if player.armor_ticks > 0:
		lines.append("Blindaje activo")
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
