class_name WitchDice
extends Node
## Single-use physical reroll selected from the shared protection panel.
var pending: bool = false
var _tray: DiceTray
var _values: Array[int] = []
var _callback: Callable
var _rerolling: bool = false
var _used: bool = false
var _generation: int = 0


func bind_tray(tray: DiceTray) -> void:
	_tray = tray
	_tray.result_ready.connect(_on_result)


func offer(values: Array[int], damage: int, callback: Callable) -> bool:
	if not Game.spell_rejection_reason(ObjectCatalog.Objects.WITCH_DICE).is_empty():
		return false
	if pending or damage <= 0 or ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory or values.is_empty():
		return false
	for value: int in values:
		if value < 1 or value > 6:
			return false
	_generation += 1
	pending = true
	_values = values.duplicate()
	_callback = callback
	_rerolling = false
	_used = false
	Log.info("Dados de bruja · perderás %s de vida · monstruo: %s." % [Log.paint(str(damage), Log.RED), Log.dice(values, Log.RED)])
	return true


func accept() -> void:
	if not pending or _rerolling or _used:
		return
	var spell_reason: String = Game.spell_rejection_reason(ObjectCatalog.Objects.WITCH_DICE)
	if not spell_reason.is_empty():
		Log.reject(Log.paint(spell_reason, Log.GOLD))
		decline()
		return
	if ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory:
		decline()
		return
	_used = true
	_rerolling = true
	Game.events.action_sound_requested.emit(&"magic")
	Log.info(Log.paint("Usas los dados de bruja: repites todos los dados del monstruo.", Log.GOLD))
	_start_reroll.call_deferred(_generation)


func _start_reroll(generation: int) -> void:
	if generation != _generation or not pending:
		return
	if not _tray.request_roll(_values.size()):
		_tray.roll_failed.emit("No se pudieron repetir los dados del monstruo.")


func decline() -> void:
	if not pending or _rerolling or _used:
		return
	_rerolling = true
	Log.info(Log.paint("Conservas el resultado sin usar los dados de bruja.", Log.GOLD))
	_deliver.call_deferred(_values.duplicate(), _generation)


func _on_result(values: Array[int]) -> void:
	if not pending or not _rerolling or not _used:
		return
	var valid: bool = values.size() == _values.size()
	for value: int in values:
		if value < 1 or value > 6:
			valid = false
	if not valid:
		_tray.roll_failed.emit("Resultado inválido de los dados de bruja.")
		return
	_rerolling = false
	Log.info("Dados de bruja · %s → %s." % [Log.dice(_values, Log.RED), Log.dice(values, Log.RED)])
	_deliver.call_deferred(values.duplicate(), _generation)


func _deliver(values: Array[int], generation: int) -> void:
	if not pending or generation != _generation:
		return
	var callback: Callable = _callback
	var used: bool = _used
	cancel()
	if used:
		Game.remove_object(ObjectCatalog.Objects.WITCH_DICE)
	if callback.is_valid():
		callback.call(values)


func cancel() -> void:
	_generation += 1
	pending = false
	_rerolling = false
	_used = false
	_callback = Callable()


func _exit_tree() -> void:
	_generation += 1
	pending = false
	_callback = Callable()
