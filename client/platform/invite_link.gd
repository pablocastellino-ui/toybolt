extends RefCounted
## Dato de conexión de una invitación: "race:host:puerto". Provisional hasta que
## existan los grupos (etapa 6). Lo que llega es un dato no confiable.

const ConnectScreen: GDScript = preload("res://ui/connect_screen.gd")

const PREFIX: String = "race:"
const MAX_LENGTH: int = 256


static func build(host: String, port: int) -> String:
	return "%s%s:%d" % [PREFIX, host, port]


## {"host": String, "port": int}, o vacío si no es válido.
static func parse(text: String) -> Dictionary:
	if text.length() > MAX_LENGTH or not text.begins_with(PREFIX):
		return {}
	var rest: String = text.substr(PREFIX.length())
	# Lista cerrada de caracteres: "$" de una expresión regular admite un salto final.
	if RegEx.create_from_string("[^A-Za-z0-9.:-]").search(rest) != null:
		return {}
	var cut: int = rest.rfind(":")
	if cut <= 0:
		return {}
	var host: String = rest.substr(0, cut)
	var number: String = rest.substr(cut + 1)
	if number.is_empty() or number.length() > 5 \
			or RegEx.create_from_string("[^0-9]").search(number) != null:
		return {}
	var port: int = number.to_int()
	if port < 1 or port > 65535 or not ConnectScreen.is_valid_host(host):
		return {}
	return {"host": host, "port": port}
