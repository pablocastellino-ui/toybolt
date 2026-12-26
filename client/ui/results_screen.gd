extends Control
## Clasificación final.

signal repeat_requested
signal change_requested

const UiStyle: GDScript = preload("res://ui/ui_style.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

## Filas: position, paint, player, archetype, seconds (negativo si no llegó) y,
## en línea, bot.
var rows: Array[Dictionary] = []
var audio: AudioDirector
var repeat_text: String = "Repetir"
var change_text: String = "Cambiar vehículo"


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 900.0)
	content.add_child(UiStyle.label("Resultados", 56, UiStyle.ACTION))
	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation", 60)
	table.add_theme_constant_override("v_separation", 8)
	content.add_child(table)
	for title: String in ["Puesto", "Número", "Vehículo", "Tiempo"]:
		table.add_child(UiStyle.label(title, 24, UiStyle.SECONDARY))
	for row: Dictionary in rows:
		var color: Color = UiStyle.ACTION if row["player"] else UiStyle.CREAM
		table.add_child(UiStyle.label("%d.º" % row["position"], 32, color))
		table.add_child(_number(row["paint"]))
		var you: String = "  (tú)" if row["player"] else ""
		if row.get("bot", false):
			you = "  (bot)"
		table.add_child(UiStyle.label(row["archetype"] + you, 32, color))
		table.add_child(UiStyle.label(format_time(row["seconds"]), 32, color))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	content.add_child(buttons)
	var repeat: Button = _button(buttons, repeat_text, repeat_requested)
	UiStyle.primary(repeat)
	_button(buttons, change_text, change_requested)
	repeat.grab_focus.call_deferred()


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


func _number(paint: int) -> Control:
	var panel := PanelContainer.new()
	var color: Color = ToyPalette.COLORS[paint as ToyPalette.Paint]
	var style: StyleBoxFlat = UiStyle.box(color, UiStyle.CREAM, 2)
	style.set_content_margin_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(56, 0)
	var label: Label = UiStyle.label(str(paint + 1), 28,
			UiStyle.INK if color.get_luminance() > 0.45 else UiStyle.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return panel
