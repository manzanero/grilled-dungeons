class_name MagicRing
extends Node

var player: Player
var tray: DiceTray
var pending: bool = false
var _rolling: bool = false
var _resume_ready: bool = false
var _cell: Cell
var _position: Vector3
var _entered: bool = false


func bind_player(owner_player: Player, blue: DiceTray) -> void:
	player = owner_player
	tray = blue
	tray.result_ready.connect(_on_result)
	tray.roll_failed.connect(_on_failed)
	tray.roll_cancelled.connect(_on_cancelled)


func begin_arrival(entered: bool) -> void:
	if pending or int(Game.character.get("ring_health_bonus", 0)) > 0:
		return
	_cell = player.current_cell
	_position = player.global_position
	_entered = entered
	pending = true
	player.ring_roll_pending = true
	retry()


func _arrival_valid() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and not player.get_tree().paused and not player.is_dead and not player.is_completed and not player.is_moving and not player.combat.active and is_instance_valid(_cell) and player.current_cell == _cell and player.level.cells.get(_cell.grid_position) == _cell and player.global_position.is_equal_approx(_position) and bool(Game.character.get("has_ring", false))


func retry() -> void:
	if not pending or _rolling or _resume_ready or not _arrival_valid():
		return
	if not is_instance_valid(tray) or not tray.is_node_ready() or tray.busy:
		return
	for other: DiceTray in player.equipment_dice_trays:
		if is_instance_valid(other) and other.busy:
			return
	if not tray.configure_result(DiceTray.ResultFormat.RESULT):
		return
	_rolling = true
	tray.show()
	tray.values_label.tooltip_text = "Anillo mágico: 1d6 sin bonos. Aumenta por igual tu salud actual y máxima."
	player.environment_message = "Anillo mágico: tirando 1d6 de salud…"
	player.combat.summary = player.environment_message
	player.construction_state_changed.emit()
	if not tray.request_roll(1):
		_mark_retry("No se pudo iniciar la tirada del anillo.")
		return
	Log.info("Anillo mágico: tirando %s sin bonos para aumentar la salud actual y máxima." % Log.paint("1d6", Log.BLUE))


func _on_result(values: Array[int]) -> void:
	if not pending or not _rolling:
		return
	if not _arrival_valid() or int(Game.character.get("ring_health_bonus", 0)) > 0:
		cancel()
		return
	if values.size() != 1 or values[0] < 1 or values[0] > 6:
		_mark_retry("Resultado del anillo inválido.")
		return
	_rolling = false
	_resume_ready = true
	var bonus: int = values[0]
	# Add equally, preserving the exact amount of missing health.
	Game.character["ring_health_bonus"] = bonus
	Game.character["max_health"] = int(Game.character.max_health) + bonus
	player.combat.health += bonus
	player.environment_message = "Anillo mágico: +%d de salud actual y máxima (%d/%d)." % [bonus, player.combat.health, int(Game.character.max_health)]
	player.combat.summary = player.environment_message
	Log.info("Anillo mágico · 1d6: %s. Salud actual y máxima: %s (%d/%d)." % [Log.dice(values), Log.paint("+%d" % bonus, Log.GREEN), player.combat.health, int(Game.character.max_health)])
	Game.events.stats_changed.emit()


func _process(_delta: float) -> void:
	if not pending or not _resume_ready or get_tree().paused:
		return
	if not _arrival_valid():
		cancel()
		return
	var entered: bool = _entered
	_release()
	# Resume after the utility result's shared signal has finished dispatching.
	player._resolve_arrival_contents(entered)
	player.construction_state_changed.emit()


func _mark_retry(reason: String) -> void:
	if not pending:
		return
	_rolling = false
	tray.cancel_roll()
	player.environment_message = reason + " Pulsa una dirección para repetir la tirada; no te moverás."
	player.combat.summary = player.environment_message
	Log.info(Log.paint(player.environment_message, Log.GOLD))
	player.construction_state_changed.emit()


func _on_failed(reason: String) -> void:
	if _rolling:
		_mark_retry("Tirada del anillo interrumpida: " + reason)


func _on_cancelled() -> void:
	if _rolling:
		_mark_retry("Tirada del anillo cancelada.")


func _release() -> void:
	pending = false
	_rolling = false
	_resume_ready = false
	if is_instance_valid(player):
		player.ring_roll_pending = false


func cancel() -> void:
	if not pending:
		return
	_release()
	if is_instance_valid(tray) and tray.is_inside_tree():
		tray.cancel_roll()
	if is_instance_valid(player) and player.is_inside_tree():
		player.construction_state_changed.emit()


func _exit_tree() -> void:
	_release()
