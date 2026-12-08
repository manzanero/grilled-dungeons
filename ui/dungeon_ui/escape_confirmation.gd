class_name EscapeConfirmation
extends DungeonDialog

var player: Player
var _owns_pause: bool = false


func _ready() -> void:
	super._ready()
	confirmed.connect(_confirm)
	canceled.connect(cancel)
	get_ok_button().name = "ConfirmEscapeButton"
	get_cancel_button().name = "CancelEscapeButton"


func bind_player(new_player: Player) -> void:
	player = new_player
	player.escape_requested.connect(_offer)
	player.combat.finished.connect(_on_combat_finished)


func _offer() -> void:
	if not player.escape_request_is_current() or get_tree().paused:
		player.cancel_escape()
		return
	dialog_text = "¿Huir de %s?\nEl monstruo recuperará toda su salud.\n\n" % player.combat.enemy.name
	if Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR):
		dialog_text += "El Oso leal cubrirá tu retirada: no perderás salud, pero se marchará y perderás su dado extra."
	else:
		dialog_text += "Perderás 1 de salud al huir."
		if player.combat.health <= 1:
			dialog_text += "\nCon tu salud actual, la huida es mortal."
			if ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory and ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.equipment.values():
				dialog_text += " Las sandalias mágicas podrán rescatarte si tienen un destino válido."
	_owns_pause = true
	get_tree().paused = true
	open()
	get_cancel_button().grab_focus()


func _confirm() -> void:
	if not _owns_pause:
		return
	hide()
	_release_pause()
	if is_instance_valid(player):
		player.confirm_escape()


func cancel() -> void:
	hide()
	_release_pause()
	if is_instance_valid(player):
		player.cancel_escape()


func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _on_combat_finished(_outcome: String) -> void:
	if _owns_pause:
		cancel()


func _process(_delta: float) -> void:
	if _owns_pause and (not is_instance_valid(player) or not get_tree().paused or not player.escape_request_is_current()):
		cancel()


func _exit_tree() -> void:
	# Do not emit gameplay/HUD signals during scene teardown.
	if is_instance_valid(player):
		player.escape_confirmation_pending = false
	_release_pause()
