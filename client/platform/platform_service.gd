extends Node
## Interfaz de tienda (especificación técnica 9). Cada tienda la implementa.
## Todas las operaciones son asíncronas y devuelven un resultado explícito.

## Llegó una invitación que todavía no se había visto.
signal invite_received(invite: Invite)
## La superposición de la tienda se abrió o se cerró.
signal overlay_changed(active: bool)

enum PaymentOutcome { AUTHORIZED, CANCELLED, ERROR }


class Result:
	extends RefCounted
	## Vacío si salió bien; si no, un código de error.
	var error: String = ""
	var value: Variant = null

	func ok() -> bool:
		return error.is_empty()

	static func success(result: Variant = null) -> Result:
		var made := Result.new()
		made.value = result
		return made

	static func failure(code: String) -> Result:
		var made := Result.new()
		made.error = code
		return made


class Friend:
	extends RefCounted
	var id: String = ""
	var display_name: String = ""
	var online: bool = false


class Invite:
	extends RefCounted
	var id: String = ""
	var from_id: String = ""
	var from_name: String = ""
	## Dato de conexión: texto externo, no confiable.
	var connect_data: String = ""


## Nombre del proveedor que entiende el backend.
func provider_id() -> String:
	return ""


## Nombre del jugador en la tienda; vacío antes de iniciar.
func display_name() -> String:
	return ""


func is_overlay_active() -> bool:
	return false


func start() -> Result:
	return await _unsupported()


## value: String, credencial temporal para el backend.
func get_ticket() -> Result:
	return await _unsupported()


## value: Array[Friend].
func get_friends() -> Result:
	return await _unsupported()


func send_invite(_friend_id: String, _connect_data: String) -> Result:
	return await _unsupported()


## value: Array[Invite] pendientes.
func get_invites() -> Result:
	return await _unsupported()


func dismiss_invite(_invite_id: String) -> Result:
	return await _unsupported()


## Pide al jugador que autorice el pago de una transacción de la tienda.
func authorize_payment(_transaction_id: String) -> PaymentOutcome:
	await _unsupported()
	return PaymentOutcome.ERROR


func _unsupported() -> Result:
	await (Engine.get_main_loop() as SceneTree).process_frame
	return Result.failure("unsupported")
