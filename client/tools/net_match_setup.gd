extends SceneTree
## Datos de una partida de prueba, como los daría el backend: certificado, clave, clave
## de pases y un pase por jugador. Los escribe en --out=CARPETA (--players=1..8).
## Contiene secretos: quien lo usa borra la carpeta al terminar.


func _initialize() -> void:
	var out: String = ""
	var players: int = 0
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--players="):
			players = argument.trim_prefix("--players=").to_int()
	if out.is_empty() or players < 1 or players > RaceConfig.MAX_PARTICIPANTS:
		printerr("Uso: --out=CARPETA --players=1..8")
		quit(2)
		return
	var crypto := Crypto.new()
	var key: CryptoKey = crypto.generate_rsa(2048)
	var certificate: X509Certificate = crypto.generate_self_signed_certificate(key,
			"CN=" + NetEnetTransport.TLS_NAME, "20200101000000", "20490101000000")
	# Godot incluye el NUL final al convertir el PEM a texto y lo informa.
	Engine.print_error_messages = false
	var certificate_pem: String = certificate.save_to_string()
	var key_pem: String = key.save_to_string()
	Engine.print_error_messages = true
	var id: PackedByteArray = crypto.generate_random_bytes(NetTicket.MATCH_ID_SIZE)
	var hex: String = id.hex_encode()
	var uuid: String = "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
			hex.substr(12, 4), hex.substr(16, 4), hex.substr(20)]
	var ticket_key: PackedByteArray = crypto.generate_random_bytes(NetTicket.KEY_SIZE)
	var expires: int = int(Time.get_unix_time_from_system()) + NetTicket.LIFETIME_SECONDS
	var tickets: Array[String] = []
	for seat: int in players:
		tickets.append(Marshalls.raw_to_base64(
				NetTicket.create(ticket_key, id, seat, expires)))
	if not (_write(out.path_join("cert.pem"), certificate_pem)
			and _write(out.path_join("key.pem"), key_pem)
			and _write(out.path_join("match.json"), JSON.stringify({"matchId": uuid,
					"ticketKey": ticket_key.hex_encode(), "tickets": tickets}))):
		printerr("No se puede escribir en %s" % out)
		quit(1)
		return
	quit(0)


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(text)
