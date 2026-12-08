class_name LuckPendant
extends Node
## Holds a damaging outcome until the player declines or one physical die settles.
var pending: bool = false
var context: String = ""
var dialog: DamageProtectionChoice
var _tray: DiceTray
var _values: Array[int] = []
var _callback: Callable
var _spend: Callable
var _rerolling: bool = false
var _used: bool = false
var _generation: int = 0


func bind_tray(tray: DiceTray) -> void:
	_tray = tray
	_tray.result_ready.connect(_on_result)


func offer(kind: String, values: Array[int], consequence: String, callback: Callable, spend: Callable = Callable(), show_choice: bool = true) -> bool:
	if pending or ObjectCatalog.Objects.LUCK_PENDAT not in Game.character.inventory or values.is_empty():
		return false
	for value: int in values:
		if value < 1 or value > 6:
			return false
	_generation += 1
	pending = true
	context = kind
	_values = values.duplicate()
	_callback = callback
	_spend = spend
	_rerolling = false
	_used = false
	Log.info("Colgante de la suerte · %s · dados: %s." % [Log.paint(consequence, Log.GOLD), Log.dice(values)])
	if show_choice:
		var available: Array[int] = [ObjectCatalog.Objects.LUCK_PENDAT]
		if not is_instance_valid(dialog) or not dialog.present(consequence + "\nTus dados: %s." % str(values), available, _on_choice):
			cancel()
			return false
	return true


func _on_choice(index: int) -> void:
	if index == ObjectCatalog.Objects.LUCK_PENDAT:
		accept()
	else:
		decline()


func accept() -> void:
	if not pending or _rerolling or _used:
		return
	if ObjectCatalog.Objects.LUCK_PENDAT not in Game.character.inventory:
		decline()
		return
	_used = true
	_rerolling = true
	Game.events.action_sound_requested.emit(&"magic")
	if context == "trap" and is_instance_valid(dialog):
		dialog.cancel()
	if _spend.is_valid():
		_spend.call()
	Log.info(Log.paint("Usas el colgante: repites tu dado menor.", Log.GOLD))
	_start_reroll.call_deferred(_generation)


func _start_reroll(generation: int) -> void:
	if generation != _generation or not pending:
		return
	if not _tray.request_reroll_lowest(_values):
		_tray.roll_failed.emit("No se pudo repetir el dado del colgante.")


func decline() -> void:
	if not pending or _rerolling or _used:
		return
	if context == "trap" and is_instance_valid(dialog):
		dialog.cancel()
	_rerolling = true # Ignore a second button/cancel event while delivery is queued.
	Log.info(Log.paint("Conservas el resultado sin usar el colgante.", Log.GOLD))
	_deliver.call_deferred(_values.duplicate(), _generation)


func _on_result(values: Array[int]) -> void:
	if not pending or not _rerolling or not _used:
		return
	var valid: bool = values.size() == _values.size()
	var selected: int = _values.find(_values.min())
	for index: int in range(values.size()):
		if values[index] < 1 or values[index] > 6 or (index != selected and (index >= _values.size() or values[index] != _values[index])):
			valid = false
	if not valid:
		_tray.roll_failed.emit("Resultado inválido al repetir el dado del colgante.")
		return
	_rerolling = false
	Log.info("Colgante · %s → %s." % [Log.dice(_values), Log.dice(values)])
	_deliver.call_deferred(values.duplicate(), _generation)


func _deliver(values: Array[int], generation: int) -> void:
	if not pending or generation != _generation:
		return
	var callback: Callable = _callback
	cancel()
	if callback.is_valid():
		callback.call(values)


func cancel() -> void:
	if context == "trap" and is_instance_valid(dialog):
		dialog.cancel()
	_generation += 1
	pending = false
	context = ""
	_rerolling = false
	_callback = Callable()
	_spend = Callable()


func _exit_tree() -> void:
	_generation += 1
	pending = false
	_callback = Callable()
	_spend = Callable()

