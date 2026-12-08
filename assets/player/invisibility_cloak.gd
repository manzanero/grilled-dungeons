class_name InvisibilityCloak
extends Node

var player: Player
var tray: DiceTray
var pending: bool = false
var _awaiting_result: bool = false
var _generation: int = 0
var _encounter_generation: int = -1
var _cell: Cell
var _origin: Cell
var _position: Vector3
var _enemy: MonsterCatalog.MonsterDefinition
var _enemy_health: int = -1
var _round: int = -1
var _summary_before: String = ""


func bind_player(owner_player: Player, blue: DiceTray) -> void:
	player = owner_player
	tray = blue
	tray.result_ready.connect(_on_result)
	tray.roll_failed.connect(_on_failed)
	tray.roll_cancelled.connect(_on_cancelled)
	player.combat.finished.connect(_on_encounter_finished)


func rejection_reason() -> String:
	if pending:
		return "Ya estás resolviendo la capa."
	if not is_instance_valid(player) or not player.can_change_equipment() or player.monster_travel_pending:
		return "Debes estar parado, sin acciones ni tiradas pendientes."
	if ObjectCatalog.Objects.INVISIBILITY_CLOAK not in player.inventory:
		return "No tienes la capa en tu inventario."
	if not player.combat.active or player.combat.enemy_health <= 0:
		return "Solo puedes usarla al principio o entre asaltos de un combate."
	if player.is_fighting_dragon():
		return "La capa no funciona contra el dragón."
	var cell: Cell = player._encounter_cell
	if not is_instance_valid(cell) or player.level.cells.get(cell.grid_position) != cell or cell.get_encounter() != player.combat.enemy or cell.is_monster_walking or cell.monster_entry_pending:
		return "El monstruo del encuentro no está preparado."
	if not is_instance_valid(tray) or not tray.is_node_ready() or tray.busy:
		return "Los dados no están preparados."
	return ""


func try_use() -> bool:
	var reason: String = rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes usar la Capa de invisibilidad: " + reason, Log.GOLD))
		return false
	if not tray.configure_result(DiceTray.ResultFormat.RESULT):
		return false
	_generation += 1
	_encounter_generation = player.combat.generation
	_cell = player._encounter_cell
	_origin = player.current_cell
	_position = player.global_position
	_enemy = player.combat.enemy
	_enemy_health = player.combat.enemy_health
	_round = player.combat.round_number
	_summary_before = player.combat.summary
	pending = true
	_awaiting_result = true
	player.combat.cloak_roll_pending = true
	tray.show()
	tray.values_label.tooltip_text = "Capa: 1d6 sin bonos. 1–3: asalto automático; 4–6: el monstruo se marcha con su tesoro."
	player.combat.summary = "Capa de invisibilidad: tirando 1d6…"
	player.combat.changed.emit()
	if not tray.request_roll(1):
		cancel("No se pudo iniciar la tirada de la capa.")
		return false
	Log.info("Usas %s: tirando %s sin bonos." % [Log.paint("Capa de invisibilidad", Log.GOLD), Log.paint("1d6", Log.BLUE)])
	return true


func _same_encounter() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and player.combat.active and player.combat.generation == _encounter_generation and player.combat.enemy == _enemy and player.combat.round_number == _round and player.current_cell == _origin and player._encounter_cell == _cell and player.global_position.is_equal_approx(_position)


func _context_valid() -> bool:
	return _same_encounter() and not player.get_tree().paused and not player.is_dead and not player.is_completed and not player.is_moving and not player._approaching_encounter and not player.monster_travel_pending and not player.ranged_roll_pending and not player.trap_roll_pending and not player.chest_roll_pending and not player.is_building and not player.is_drawing_room and not player.escape_confirmation_pending and not player.combat.round_pending and not player.combat.healing_roll_pending and player.combat.enemy_health == _enemy_health and is_instance_valid(_cell) and _cell.get_encounter() == _enemy and not player.is_fighting_dragon() and ObjectCatalog.Objects.INVISIBILITY_CLOAK in player.inventory


func _on_result(values: Array[int]) -> void:
	if not pending or not _awaiting_result:
		return
	if not _context_valid() or values.size() != 1 or values[0] < 1 or values[0] > 6:
		cancel("Tirada de capa interrumpida o inválida. Puedes volver a intentarlo.")
		return
	_awaiting_result = false
	Log.info("Capa de invisibilidad · 1d6: %s." % Log.dice(values))
	if values[0] <= 3:
		player.combat.summary = "Te descubren: comienza un asalto automáticamente."
		Log.info(Log.paint(player.combat.summary, Log.GOLD))
		player.combat.changed.emit()
		# Wait until this utility result has finished dispatching to shared listeners.
		_begin_detected_round.call_deferred(_generation)
		return
	_release()
	if not player.remove_monster_with_cloak():
		Log.info(Log.paint("El encuentro ha cambiado; la capa no retira ningún monstruo.", Log.GOLD))


func _begin_detected_round(generation: int) -> void:
	if generation != _generation or not pending or _awaiting_result:
		return
	if not _context_valid() or tray.busy:
		cancel("El asalto de la capa se ha cancelado porque cambió el encuentro.")
		return
	_release()
	player.combat.fight_round()


func _release() -> void:
	pending = false
	_awaiting_result = false
	if is_instance_valid(player) and is_instance_valid(player.combat):
		player.combat.cloak_roll_pending = false


func cancel(message: String = "") -> void:
	if not pending:
		return
	var restore_summary: bool = _same_encounter()
	_generation += 1
	_release()
	if is_instance_valid(tray) and tray.is_inside_tree():
		tray.cancel_roll()
	if is_instance_valid(player) and player.is_inside_tree():
		if restore_summary:
			player.combat.summary = _summary_before
		if not message.is_empty():
			Log.info(Log.paint(message, Log.GOLD))
		player.combat.changed.emit()


func _on_failed(reason: String) -> void:
	cancel("Tirada de capa interrumpida: %s." % reason)


func _on_cancelled() -> void:
	cancel("Tirada de capa cancelada.")


func _on_encounter_finished(_outcome: String) -> void:
	cancel()


func _exit_tree() -> void:
	_generation += 1
	_release()
