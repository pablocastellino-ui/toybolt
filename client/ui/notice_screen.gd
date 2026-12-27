extends Control
## Un aviso con un solo botón: conectando, o por qué se terminó la conexión.

signal dismissed

const UiStyle: GDScript = preload("res://ui/ui_style.gd")

var title: String = ""
var message: String = ""
var button_text: String = "Volver"
var is_error: bool = false


func _ready() -> void:
	var content: VBoxContainer = UiStyle.package_screen(self, 800.0)
	content.add_child(UiStyle.label(title, 48, UiStyle.ERROR if is_error else UiStyle.ACTION))
	var text: Label = UiStyle.label(message, 30)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 720.0
	content.add_child(text)
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(0, 70)
	UiStyle.primary(button)
	button.pressed.connect(dismissed.emit)
	content.add_child(button)
	UiStyle.focus_later(button)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismissed.emit()


## Mensaje para el motivo de cierre de NetClient.
static func closed_message(reason: String) -> String:
	match reason:
		"version_mismatch":
			return "El servidor usa otra versión del juego. Actualiza el juego o el servidor."
		"server_full":
			return "La sala está llena."
		"race_in_progress":
			return "Hay una carrera en curso. Intenta de nuevo cuando termine."
		"session_expired":
			return "Se venció tu lugar en la carrera: pasó demasiado tiempo sin conexión."
		"kicked":
			return "El servidor te expulsó por enviar datos no válidos."
		"invalid_ticket":
			return "El pase para la carrera venció o no es válido."
		"server_closed":
			return "El servidor se cerró."
		"replaced":
			return "Tu lugar lo tomó otra conexión de esta misma sesión."
		"timeout":
			return "No se pudo conectar con el servidor. Revisa la dirección, el puerto y la red."
	return "Se cerró la conexión."
