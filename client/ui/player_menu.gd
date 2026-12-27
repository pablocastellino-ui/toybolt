extends RefCounted
## Acciones sobre otro jugador (RF-49): se abre desde el grupo, los amigos y los resultados.

const ChoiceDialog: GDScript = preload("res://ui/choice_dialog.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const Social: GDScript = preload("res://platform/social.gd")

const REASONS: Dictionary[String, String] = {
	"abuse": "Insultos o acoso",
	"cheating": "Trampas",
	"name": "Nombre ofensivo",
	"other": "Otro motivo",
}


## extra: opciones propias de la pantalla, antes de las comunes.
static func open(parent: Node, social: Social, audio: AudioDirector, player_id: String,
		player_name: String, extra: Array[Dictionary] = [], match_id: String = "") -> ChoiceDialog:
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.title = player_name
	dialog.audio = audio
	dialog.cancel = func() -> void: pass
	var choices: Array[Dictionary] = extra.duplicate()
	if not social.friends.any(func(friend: Dictionary) -> bool:
			return friend["playerId"] == player_id):
		choices.append({"text": "Agregar como amigo",
				"action": social.add_friend.bind(player_id)})
	var silenced: bool = social.muted.has(player_id)
	choices.append({"text": "Volver a oír" if silenced else "Silenciar",
			"action": social.set_muted.bind(player_id, not silenced)})
	choices.append({"text": "Bloquear", "action": social.block.bind(player_id)})
	choices.append({"text": "Denunciar",
			"action": _report.bind(parent, social, audio, player_id, player_name, match_id)})
	choices.append({"text": "Cerrar", "action": Callable()})
	dialog.choices = choices
	parent.add_child(dialog)
	return dialog


static func _report(parent: Node, social: Social, audio: AudioDirector, player_id: String,
		player_name: String, match_id: String) -> void:
	var dialog: ChoiceDialog = ChoiceDialog.new()
	dialog.title = "Denunciar a " + player_name
	dialog.audio = audio
	dialog.cancel = func() -> void: pass
	for reason: String in REASONS:
		dialog.choices.append({"text": REASONS[reason],
				"action": social.report.bind(player_id, reason, match_id)})
	dialog.choices.append({"text": "Cancelar", "action": Callable()})
	parent.add_child(dialog)
