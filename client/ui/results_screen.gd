extends Control
## Clasificación final.

signal repeat_requested
signal change_requested
## Elegido un jugador de la partida (rows con "player_id").
signal player_selected(row: Dictionary)

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

const CROWDED_ROWS: int = 8

## Filas: position, paint, player, vehicle, seconds (negativo si no llegó) y,
## en línea, bot. En una partida del backend, además name y player_id (vacío en los bots).
## En batalla, además kills y survived (segundos hasta la eliminación; negativo si sigue
## en pie), y no se muestra seconds.
var rows: Array[Dictionary] = []
var audio: AudioDirector
var repeat_text: String = "Repetir"
var change_text: String = "Cambiar vehículo"


func _ready() -> void:
	var named: bool = not rows.is_empty() and rows[0].has("name")
	var content: VBoxContainer = UiStyle.package_screen(self, 1640.0 if named else 900.0)
	if named:
		UiStyle.compact(theme)
	var battle: bool = not rows.is_empty() and rows[0].has("kills")
	var won: bool = battle and rows.any(func(row: Dictionary) -> bool:
		return row["player"] and row["position"] == 1)
	content.add_child(UiStyle.label("Ganaste la batalla" if won else "Resultados", 56,
			UiStyle.ACTION))
	var table := GridContainer.new()
	table.columns = 6 if named else 5 if battle else 4
	table.add_theme_constant_override("h_separation", 40 if named else 60)
	# Con muchos participantes las filas se achican para que la tabla entre en la pantalla.
	var crowded: bool = rows.size() > CROWDED_ROWS
	var size: int = 22 if crowded else 32
	table.add_theme_constant_override("v_separation", 2 if crowded else 8)
	content.add_child(table)
	var titles: Array[String] = ["Puesto", "Número", "Vehículo", "Tiempo"]
	if named:
		titles = ["Puesto", "Número", "Jugador", "Vehículo", "Tiempo", ""]
	elif battle:
		titles = ["Puesto", "Número", "Vehículo", "Desarmes", "Resistió"]
	for title: String in titles:
		table.add_child(UiStyle.label(title, 24, UiStyle.SECONDARY))
	for row: Dictionary in rows:
		var color: Color = UiStyle.ACTION if row["player"] else UiStyle.CREAM
		table.add_child(UiStyle.label("%d.º" % row["position"], size, color))
		table.add_child(_number(row["paint"], size - 4))
		var you: String = "  (tú)" if row["player"] else ""
		if row.get("bot", false):
			you = "  (bot)"
		if named:
			var player: Label = UiStyle.label(row["name"] + you, size - 2, color)
			player.custom_minimum_size.x = 660.0
			player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			table.add_child(player)
			you = ""
		table.add_child(UiStyle.label(row["vehicle"] + you, size, color))
		if battle:
			table.add_child(UiStyle.label(str(row["kills"]), size, color))
			table.add_child(UiStyle.label("En pie" if row["survived"] < 0.0
					else format_time(row["survived"]), size, color))
		else:
			table.add_child(UiStyle.label(format_time(row["seconds"]), size, color))
		if named:
			table.add_child(_actions(row))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	content.add_child(buttons)
	var repeat: Button = _button(buttons, repeat_text, repeat_requested)
	UiStyle.primary(repeat)
	_button(buttons, change_text, change_requested)
	UiStyle.focus_later(repeat)


# Sobre los bots y sobre uno mismo no hay acciones.
func _actions(row: Dictionary) -> Control:
	if row["player"] or str(row.get("player_id", "")).is_empty():
		return Control.new()
	var button := Button.new()
	button.text = "Opciones"
	button.custom_minimum_size = Vector2(150, 30 if rows.size() > CROWDED_ROWS else 44)
	if rows.size() > CROWDED_ROWS:
		button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		player_selected.emit(row))
	return button


static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "No llegó"
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


func _button(parent: Control, text: String, request: Signal) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 70)
	button.pressed.connect(func() -> void:
		audio.play("click", AudioDirector.INTERFACE)
		request.emit())
	parent.add_child(button)
	return button


func _number(paint: int, size: int) -> Control:
	var panel := PanelContainer.new()
	var color: Color = ToyPalette.COLORS[paint as ToyPalette.Paint]
	var style: StyleBoxFlat = UiStyle.box(color, UiStyle.CREAM, 2)
	style.set_content_margin_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(56, 0)
	var label: Label = UiStyle.label(str(paint + 1), size,
			UiStyle.INK if color.get_luminance() > 0.45 else UiStyle.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return panel
