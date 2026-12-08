class_name HealthPotion
extends Node
## Owns a single shared-blue-tray action; never changes the current encounter.
var player: Player
var tray: DiceTray
var pending: bool = false
var _cell: Cell
var _position: Vector3
var _enemy: MonsterCatalog.MonsterDefinition
var _round: int = 0
var _active: bool = false
var _summary_before: String = ""
var _environment_before: String = ""


func bind_player(owner_player: Player, blue: DiceTray) -> void:
	player = owner_player
	tray = blue
	tray.result_ready.connect(_on_result)
	tray.roll_failed.connect(_on_failed)
	tray.roll_cancelled.connect(_on_cancelled)


func rejection_reason() -> String:
	if pending:
		return "Ya estás resolviendo una poción."
	if not is_instance_valid(player) or not player.can_change_equipment() or player.monster_travel_pending:
		return "Debes estar parado y sin acciones ni tiradas pendientes."
	if ObjectCatalog.Objects.HEALTH_POTION not in player.inventory:
		return "No tienes una poción de salud."
	if player.combat.health >= int(Game.character.max_health):
		return "Ya tienes la salud completa."
	if not is_instance_valid(tray) or not tray.is_node_ready() or tray.busy:
		return "Los dados no están preparados."
	return ""


func try_use() -> bool:
	var reason: String = rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes beber la poción: " + reason, Log.GOLD))
		return false
	if not tray.configure_result(DiceTray.ResultFormat.SUM):
		return false
	_cell = player.current_cell
	_position = player.global_position
	_enemy = player.combat.enemy
	_round = player.combat.round_number
	_active = player.combat.active
	_summary_before = player.combat.summary
	_environment_before = player.environment_message
	pending = true
	player.combat.healing_roll_pending = true
	tray.show()
	tray.values_label.tooltip_text = "Poción de salud: recuperas la suma de 2d6, sin bonos y sin superar tu salud máxima."
	player.environment_message = "Poción de salud: tirando 2d6 de curación…"
	player.combat.summary = player.environment_message
	player.combat.changed.emit()
	# Drinking is audible before the healing dice, not when their result arrives.
	Game.events.action_sound_requested.emit(&"potion")
	if not tray.request_roll(2):
		cancel("No se pudo iniciar la curación. Conservas la poción.")
		return false
	Log.info("Poción de salud: tirando %s de curación, sin bonos." % Log.paint("2d6", Log.BLUE))
	return true


func _context_valid() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and not player.get_tree().paused and not player.is_dead and not player.is_completed and not player.is_moving and player.current_cell == _cell and player.global_position.is_equal_approx(_position) and player.combat.enemy == _enemy and player.combat.active == _active and player.combat.round_number == _round and ObjectCatalog.Objects.HEALTH_POTION in player.inventory


func _on_result(values: Array[int]) -> void:
	if not pending:
		return
	if not _context_valid() or values.size() != 2:
		cancel("Curación interrumpida: conservas la poción.")
		return
	for face: int in values:
		if face < 1 or face > 6:
			cancel("Resultado de curación inválido: conservas la poción.")
			return
	var before: int = player.combat.health
	var health: int = mini(int(Game.character.max_health), before + values[0] + values[1])
	if health <= before:
		cancel("Ya tienes la salud completa. Conservas la poción.")
		return
	_release()
	player.combat.health = health
	Game.remove_object(ObjectCatalog.Objects.HEALTH_POTION)
	player.environment_message = "Poción de salud: recuperas %d de salud (%d/%d)." % [health - before, health, int(Game.character.max_health)]
	player.combat.summary = player.environment_message
	Log.info("Poción de salud · %s: recuperas %s de salud (%s/%d). Se consume." % [Log.dice(values), Log.paint(str(health - before), Log.GREEN), Log.paint(str(health), Log.GREEN), int(Game.character.max_health)])
	Game.events.stats_changed.emit()
	player.combat.changed.emit()


func _release() -> void:
	pending = false
	if is_instance_valid(player) and is_instance_valid(player.combat):
		player.combat.healing_roll_pending = false


func cancel(message: String = "") -> void:
	if not pending:
		return
	_release() # Cancellation signals are synchronous: stop listening first.
	if is_instance_valid(tray) and tray.is_inside_tree():
		tray.cancel_roll()
	if is_instance_valid(player) and player.is_inside_tree():
		player.combat.summary = _summary_before
		player.environment_message = _environment_before
		if not message.is_empty():
			Log.info(Log.paint(message, Log.GOLD))
		player.combat.changed.emit()


func _on_failed(reason: String) -> void:
	cancel("Curación interrumpida: %s Conservas la poción." % reason)


func _on_cancelled() -> void:
	cancel("Curación cancelada. Conservas la poción.")


func _exit_tree() -> void:
	# Do not rebuild child viewports or emit gameplay signals during teardown.
	_release()
