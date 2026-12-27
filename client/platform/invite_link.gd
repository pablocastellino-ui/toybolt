extends RefCounted
## Dato de conexión de una invitación de tienda: "group:token" (backend/SOCIAL.md).
## Lo que llega es un dato no confiable.

const PREFIX: String = "group:"
const MAX_LENGTH: int = 256


static func build(token: String) -> String:
	return PREFIX + token


## El token, o vacío si el texto no es válido.
static func parse(text: String) -> String:
	if text.length() > MAX_LENGTH or not text.begins_with(PREFIX):
		return ""
	var token: String = text.substr(PREFIX.length())
	# Lista cerrada de caracteres: "$" de una expresión regular admite un salto final.
	if RegEx.create_from_string("[^A-Za-z0-9._~+/=-]").search(token) != null:
		return ""
	return token
