class_name MonsterTraversal
extends Node
## A pulled monster really enters each crossed cell. Environment rolls use red dice.
var ranged: RangedAttack
var busy: bool = false
var current_cell: Cell
var _tray: DiceTray
var _route: Array[Cell] = []
var _cursor: int = 0
var _health: int = 0
var _enemy: MonsterCatalog.MonsterDefinition
var _generation: int = 0
var _walk_callback: Callable
var _awaiting_roll: bool = false
var _rolling: bool = false


func initialize(owner_attack: RangedAttack) -> void:
	ranged = owner_attack
	ranged.player.monster_environment_retry = retry
	ranged.player.monster_environment_resume = resume_entry


func bind_dice(tray: DiceTray) -> void:
	_tray = tray
	_tray.result_ready.connect(_on_result)
	_tray.roll_failed.connect(_on_failed)
	_tray.roll_cancelled.connect(_on_cancelled)


func begin(source: Cell, landing: Cell, health: int) -> void:
	_generation += 1
	busy = true
	current_cell = source
	_health = health
	_enemy = source.get_encounter()
	source.monster_health = health
	_route.clear()
	_cursor = 0
	var delta: Vector2i = landing.grid_position - source.grid_position
	var direction: Vector2i = Vector2i(signi(delta.x), signi(delta.y))
	var coordinate: Vector2i = source.grid_position
	while coordinate != landing.grid_position:
		coordinate += direction
		_route.append(ranged.level.cells[coordinate])
	ranged.player.monster_travel_pending = true
	if source.monster_entry_pending:
		_on_arrival(_generation)
	else:
		_advance(_generation)


func _advance(generation: int) -> void:
	if not busy or generation != _generation:
		return
	if _cursor >= _route.size():
		busy = false
		ranged.player._encounter_initial_health = _health
		ranged.player.monster_travel_pending = false
		return
	var next: Cell = _route[_cursor]
	if not is_instance_valid(next) or next.has_ring or next.get_encounter() != null:
		Log.info(Log.paint("El recorrido del monstruo ya no está disponible.", Log.GOLD))
		ranged.cancel()
		return
	var sprite: Sprite3D = current_cell.dragon_placeholder if current_cell.is_exit and current_cell.monster == null else current_cell.monster_placeholder
	var position: Vector3 = sprite.global_position
	sprite.hide()
	ranged._relocate(current_cell, next, _enemy)
	current_cell = next
	current_cell.monster_health = _health
	current_cell.monster_entry_pending = true
	_cursor += 1
	_walk_callback = _on_arrival.bind(generation)
	current_cell.monster_walk_finished.connect(_walk_callback)
	current_cell.walk_monster_from(position, ranged.monster_walk_speed)
	if not current_cell.is_monster_walking:
		_on_arrival.call_deferred(generation)


func _disconnect_walk() -> void:
	if is_instance_valid(current_cell) and _walk_callback.is_valid() and current_cell.monster_walk_finished.is_connected(_walk_callback):
		current_cell.monster_walk_finished.disconnect(_walk_callback)
	_walk_callback = Callable()


func _on_arrival(generation: int) -> void:
	if not busy or generation != _generation:
		return
	_disconnect_walk()
	if RoomCatalog.requires_environment_roll(current_cell.room_content):
		_awaiting_roll = true
		_request_roll.call_deferred(generation)
	else:
		_apply_environment(0)


func _request_roll(generation: int) -> void:
	if generation != _generation or not busy or not _awaiting_roll or _rolling:
		return
	if not is_instance_valid(_tray) or _tray.busy:
		_on_failed("Los dados del monstruo no están preparados.")
		return
	_tray.show()
	if not _tray.configure_result(DiceTray.ResultFormat.RESULT):
		_on_failed("No se pudo preparar el dado ambiental.")
		return
	_tray.values_label.tooltip_text = "%s · %s: 1d6, sin bonos." % [_enemy.name, RoomCatalog.environment_name(current_cell.room_content)]
	ranged.player.environment_message = "%s atraviesa %s: tirando 1d6…" % [_enemy.name, RoomCatalog.environment_name(current_cell.room_content)]
	ranged.player.construction_state_changed.emit()
	_rolling = true
	if not _tray.request_roll(1):
		_on_failed("No se pudo iniciar el dado ambiental.")


func _on_result(values: Array[int]) -> void:
	if not busy or not _awaiting_roll or not _rolling:
		return
	if values.size() != 1 or values[0] < 1 or values[0] > 6:
		_on_failed("No se pudo leer el dado ambiental del monstruo.")
		return
	_rolling = false
	_awaiting_roll = false
	Log.info("%s · %s · 1d6: %s." % [Log.paint(_enemy.name, Log.RED), Log.paint(RoomCatalog.environment_name(current_cell.room_content), Log.GOLD), Log.paint(str(values[0]), Log.RED)])
	_apply_environment(values[0])


func _apply_environment(face: int) -> void:
	var content: RoomCatalog.RoomContent = current_cell.room_content
	current_cell.monster_entry_pending = false
	var damage: int = RoomCatalog.environment_damage(content, face)
	var health_before_hit: int = _health
	_health = 0 if RoomCatalog.environment_kills(content, face) else maxi(0, _health - damage)
	current_cell.monster_health = _health
	if health_before_hit > _health:
		ranged.enemy_damaged.emit(current_cell, health_before_hit - _health)
	if RoomCatalog.requires_environment_roll(content) or damage > 0:
		ranged.player.environment_message = "%s · %s: salud %d/%d." % [_enemy.name, RoomCatalog.environment_name(content), _health, _enemy.max_health]
	if damage > 0 or _health == 0:
		Log.info("%s · %s: %s de daño. Salud: %s/%d." % [Log.paint(_enemy.name, Log.RED), Log.paint(RoomCatalog.environment_name(content), Log.GOLD), Log.paint("mortal" if RoomCatalog.environment_kills(content, face) else str(damage), Log.RED), Log.paint(str(_health), Log.RED), _enemy.max_health])
	ranged.player.construction_state_changed.emit()
	if _health == 0:
		busy = false
		_generation += 1
		ranged.player.monster_travel_pending = false
		if is_instance_valid(_tray):
			_tray.hide()
		ranged._on_monster_path_death(current_cell, _enemy)
		return
	_advance.call_deferred(_generation)


func _on_failed(reason: String) -> void:
	if not busy or not _awaiting_roll:
		return
	_rolling = false
	ranged.player.environment_message = reason + " Pulsa una dirección para repetir el dado del monstruo."
	Log.info(Log.paint(ranged.player.environment_message, Log.GOLD))
	ranged.player.construction_state_changed.emit()


func _on_cancelled() -> void:
	_on_failed("Tirada ambiental del monstruo cancelada.")


func resume_entry(cell: Cell) -> void:
	if not busy:
		begin(cell, cell, cell.get_encounter_health())


func retry() -> void:
	if busy and _awaiting_roll and not _rolling:
		_request_roll.call_deferred(_generation)


func cancel() -> void:
	_generation += 1
	var was_busy: bool = busy
	busy = false
	_rolling = false
	_awaiting_roll = false
	_disconnect_walk()
	if is_instance_valid(current_cell):
		current_cell._stop_monster_walk()
	if is_instance_valid(_tray) and _tray.is_inside_tree() and was_busy:
		_tray.cancel_roll()
		_tray.hide()
	if was_busy and is_instance_valid(ranged.player) and ranged.player.is_inside_tree():
		ranged.player.abort_ranged_approach()


func _exit_tree() -> void:
	_generation += 1
	busy = false
	_disconnect_walk()
