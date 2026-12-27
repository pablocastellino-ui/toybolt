extends Button
## Opción que cambia con izquierda y derecha, o al pulsarla. Sirve con teclado, mando y ratón.

signal changed(index: int)

var title: String = ""
var options: PackedStringArray = PackedStringArray()
var index: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(620, 62)
	pressed.connect(move.bind(1))
	_show()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var step: int = 0
	if event.is_action_pressed("ui_left", true):
		step = -1
	elif event.is_action_pressed("ui_right", true):
		step = 1
	if step != 0:
		accept_event()
		move(step)


## Muestra un valor sin avisar el cambio.
func show_index(value: int) -> void:
	index = value
	_show()


func move(step: int) -> void:
	index = posmod(index + step, options.size())
	_show()
	changed.emit(index)


func _show() -> void:
	text = "%s:   <  %s  >" % [title, options[index]]
