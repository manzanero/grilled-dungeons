class_name DungeonConstruction
extends Node3D

signal message_changed(message: String)
signal cell_built(cell: Cell)

const DEFINITION = preload("res://data/dungeon_definition.gd")
const CELL_SCENE: PackedScene = preload("res://assets/cell/cell.tscn")
const HIGHLIGHT: Shader = preload("res://assets/cell/construction_highlight.gdshader")

var player: Player
var level: Level
var direction: Vector2i
var target: Cell
var preview: Cell
var room_roll: int = -1
var monster_roll: int = -1
var quarter_turn: int = 0
var pending_message: String = ""
var _dice_tray: DiceTray
enum SelectionPhase { IDLE, APPROACH, ROOM, MONSTER }
var selection_phase: SelectionPhase = SelectionPhase.IDLE
# Track physical room coordinates, never the room-table roll or preview instance.
var _engineer_rerolled_cells: Dictionary[Vector2i, bool] = {}
var _engineer_reroll_pending: bool = false
var _selection_waiting_retry: bool = false


func engineer_reroll_used_for(cell: Cell) -> bool:
	return is_instance_valid(cell) and _engineer_rerolled_cells.has(cell.grid_position)


func engineer_reroll_rejection_reason() -> String:
	if int(Game.character.get("archetype", -1)) != 3:
		return "Esta habilidad pertenece a la Enana · Ingeniera."
	if not is_inside_tree() or not is_instance_valid(player) or get_tree().paused or player.is_dead or player.is_completed:
		return "No puedes usar esta habilidad ahora."
	if not player.is_building or player.is_drawing_room or selection_phase != SelectionPhase.IDLE or not is_instance_valid(preview) or not is_instance_valid(target) or target.is_revealed:
		return "Solo puedes repetir el camino en modo preview, antes de colocar la sala."
	if player.is_moving or preview.is_rotating or player.combat.active or player.monster_travel_pending or player.ring_roll_pending or player.escape_confirmation_pending or player.trap_roll_pending or player.chest_roll_pending or player.ranged_roll_pending or player.ranged_equipment_locked or player.combat.round_pending or player.combat.healing_roll_pending or player.combat.cloak_roll_pending or player.combat.opening_shot_pending:
		return "Espera a que termine la acción pendiente."
	if not is_instance_valid(_dice_tray) or not _dice_tray.is_node_ready() or _dice_tray.busy:
		return "La bandeja de dados no está disponible."
	for tray: DiceTray in player.equipment_dice_trays:
		if is_instance_valid(tray) and tray.busy:
			return "Espera a que termine la tirada pendiente."
	if engineer_reroll_used_for(target):
		return "Ya has repetido el camino en esta sala."
	if not _has_available_rooms():
		return "No quedan salas disponibles."
	return ""


func use_engineer_reroll() -> bool:
	var reason: String = engineer_reroll_rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes repetir el camino: " + reason, Log.GOLD))
		return false
	if not _dice_tray.configure_result(DiceTray.ResultFormat.SUM):
		Log.reject(Log.paint("No se pudo preparar la repetición de camino. Conservas el uso.", Log.GOLD))
		return false
	# Spend before callbacks; neither preview has consumed a room/monster quota.
	_engineer_rerolled_cells[target.grid_position] = true
	_engineer_reroll_pending = true
	preview.hide()
	preview.queue_free()
	preview = null
	player.is_building = false
	player.is_drawing_room = true
	room_roll = -1
	monster_roll = -1
	selection_phase = SelectionPhase.ROOM
	_dice_tray.show()
	_dice_tray.values_label.tooltip_text = "Ingeniera: segundo resultado de sala obligatorio, 2d6 sin bonos."
	Log.info(Log.paint("Ingeniera: descartas la sala provisional. Debes usar el segundo resultado. Uso gastado en esta sala.", Log.GOLD))
	_set_pending_message("Ingeniera: repitiendo 2d6 de sala. El segundo resultado es obligatorio…")
	_request_room_roll()
	return true


func retry_engineer_selection(new_direction: Vector2i) -> void:
	if not _engineer_reroll_pending or not _selection_waiting_retry or new_direction != direction or not player.is_drawing_room or player.is_moving or player.is_dead or player.is_completed or get_tree().paused:
		return
	if not is_instance_valid(target) or target.is_revealed or not is_instance_valid(_dice_tray) or _dice_tray.busy:
		return
	_set_pending_message("Ingeniera: reintentando la selección pendiente; el segundo resultado sigue siendo obligatorio…")
	_request_room_roll()


func _wait_for_engineer_retry(message: String) -> void:
	_selection_waiting_retry = true
	_set_pending_message(message + " Avanza en la misma dirección para reintentar. No puedes recuperar la primera sala.")
	Log.info(Log.paint(pending_message, Log.GOLD))

func initialize(new_player: Player, new_level: Level) -> void:
	player = new_player
	level = new_level
	player.construction_requested.connect(begin)
	player.construction_direction_requested.connect(handle_direction)
	player.construction_rotation_requested.connect(rotate_preview)
	player.construction_midpoint_reached.connect(_on_midpoint_reached)
	player.construction_retry_requested.connect(retry_engineer_selection)

func bind_dice(tray: DiceTray) -> void:
	if _dice_tray != null:
		return
		
	_dice_tray = tray
	_dice_tray.result_ready.connect(_on_room_result)
	_dice_tray.roll_failed.connect(_on_roll_failed)
	_dice_tray.roll_cancelled.connect(_on_roll_cancelled)


func _has_available_entries(table: Dictionary) -> bool:
	for roll: int in range(2, 13):
		if table.has(roll) and DEFINITION.available(table[roll]):
			return true
	return false


func _has_available_rooms() -> bool:
	return _has_available_entries(level.metadata.rooms)


func begin(new_direction: Vector2i) -> void:
	if player.is_moving or player.is_building or player.is_drawing_room or player.is_dead or player.is_completed or player.combat.active or player.trap_roll_pending or player.chest_roll_pending or player.ranged_roll_pending:
		return
		
	if absi(new_direction.x) + absi(new_direction.y) != 1:
		return
		
	var coordinates: Vector2i = player.grid_position + new_direction
	if not level.cells.has(coordinates):
		return
		
	var cell: Cell = level.cells[coordinates]
	if cell.is_revealed:
		return
		
	if not _has_available_rooms():
		player.combat.summary = "No quedan salas disponibles para construir."
		player.combat.changed.emit()
		return
		
	if not is_instance_valid(_dice_tray) or _dice_tray.busy:
		return
		
	direction = new_direction
	target = cell
	room_roll = -1
	monster_roll = -1
	player.is_drawing_room = true
	selection_phase = SelectionPhase.APPROACH
	_set_pending_message("Caminando al punto intermedio…")
	player.approach_construction(target, direction)


func _on_midpoint_reached() -> void:
	if not player.is_drawing_room or selection_phase != SelectionPhase.APPROACH:
		return
	selection_phase = SelectionPhase.ROOM
	_dice_tray.show()
	_set_pending_message("Tirando 2d6 para elegir la sala…")
	if not _dice_tray.configure_result(DiceTray.ResultFormat.SUM):
		cancel_pending_roll("No se pudo preparar la tirada de sala. Vuelve a avanzar.")
		return
	_dice_tray.values_label.tooltip_text = "Selección de sala: 2d6, sin bonos."
	_request_room_roll()


func _set_pending_message(message: String) -> void:
	pending_message = message
	message_changed.emit(message)
	player.construction_state_changed.emit()


func _request_room_roll() -> void:
	_selection_waiting_retry = false
	if player.is_drawing_room and not _dice_tray.request_roll(2):
		if _engineer_reroll_pending:
			_wait_for_engineer_retry("No se pudo iniciar la tirada de selección.")
		else:
			cancel_pending_roll("No se pudo iniciar la tirada de selección. Vuelve a avanzar.")


func _on_room_result(values: Array[int]) -> void:
	if not player.is_drawing_room or _selection_waiting_retry or selection_phase not in [SelectionPhase.ROOM, SelectionPhase.MONSTER]:
		return
	if values.size() != 2 or values[0] < 1 or values[0] > 6 or values[1] < 1 or values[1] > 6:
		if _engineer_reroll_pending:
			_wait_for_engineer_retry("No se pudo leer la tirada de selección.")
		else:
			cancel_pending_roll("No se pudo leer la tirada de selección. Vuelve a avanzar.")
		return
	if not is_instance_valid(target) or target.is_revealed:
		cancel_pending_roll("La celda ya no está disponible. Vuelve a avanzar.")
		return
	var roll: int = values[0] + values[1]
	var selecting_monster: bool = selection_phase == SelectionPhase.MONSTER
	Log.info("Selección de %s · 2d6: %s = %s." % ["monstruo" if selecting_monster else "sala", Log.dice(values), Log.paint(str(roll), Log.GOLD)])
	var table: Dictionary = level.metadata.monsters if selecting_monster else level.metadata.rooms
	var selected_roll: int = DEFINITION.resolve_roll(table, roll)
	if selected_roll == 0:
		if selecting_monster:
			Log.info(Log.paint("No quedan monstruos disponibles: la sala queda sin monstruo.", Log.GOLD))
			_finish_selection()
		else:
			cancel_pending_roll("No quedan salas disponibles para construir.")
		return
	if selected_roll != roll:
		var fallback_message: String = "%s %d agotad%s: se elige la siguiente disponible, %d. Sin repetir dados." % ["Monstruo" if selecting_monster else "Sala", roll, "o" if selecting_monster else "a", selected_roll]
		_set_pending_message(fallback_message)
		Log.info(Log.paint(fallback_message, Log.GOLD))
	roll = selected_roll
	if selecting_monster:
		monster_roll = roll
		_finish_selection()
		return
	room_roll = roll
	var room: Dictionary = table[roll]
	if int(room.content) == RoomCatalog.RoomContent.MONSTER and _has_available_entries(level.metadata.monsters):
		selection_phase = SelectionPhase.MONSTER
		_set_pending_message("Sala %d seleccionada. Tirando 2d6 para elegir el monstruo…" % room_roll)
		_dice_tray.values_label.tooltip_text = "Selección de monstruo: 2d6, sin bonos."
		_request_room_roll()
	else:
		_finish_selection()


func _finish_selection() -> void:
	_engineer_reroll_pending = false
	_selection_waiting_retry = false
	selection_phase = SelectionPhase.IDLE
	player.is_drawing_room = false
	pending_message = ""
	_show_preview()


func cancel_pending_roll(message: String = "") -> void:
	if not player.is_drawing_room:
		return
	# Unlock before cancelling the tray, since it emits cancellation synchronously.
	_engineer_reroll_pending = false
	_selection_waiting_retry = false
	selection_phase = SelectionPhase.IDLE
	player.cancel_construction_approach()
	target = null
	room_roll = -1
	monster_roll = -1
	pending_message = ""
	if is_instance_valid(_dice_tray) and _dice_tray.is_inside_tree():
		_dice_tray.show()
		_dice_tray.cancel_roll()
	if not message.is_empty():
		Log.info(Log.paint(message, Log.GOLD))
		player.combat.summary = message
		player.combat.changed.emit()
	player.construction_state_changed.emit()


func _on_roll_failed(reason: String) -> void:
	if _engineer_reroll_pending:
		_wait_for_engineer_retry("Tirada interrumpida: " + reason)
		return
	cancel_pending_roll("Tirada de selección interrumpida: %s Vuelve a avanzar." % reason)


func _on_roll_cancelled() -> void:
	if _engineer_reroll_pending:
		_wait_for_engineer_retry("Tirada de selección cancelada.")
		return
	cancel_pending_roll("Tirada de selección cancelada. Vuelve a avanzar.")


func _exit_tree() -> void:
	if is_instance_valid(player):
		player.is_drawing_room = false


func _show_preview() -> void:
	preview = CELL_SCENE.instantiate() as Cell
	var rooms: Dictionary = level.metadata.rooms
	var room: Dictionary = rooms[room_roll]
	preview.initialize(room.index, quarter_turn, true, level.metadata.theme)
	preview.room_content = int(room.content) as RoomCatalog.RoomContent
	if monster_roll >= 2:
		var monster_entry: Dictionary = level.metadata.monsters[monster_roll]
		preview.monster = MonsterCatalog.get_by_index(int(monster_entry.index))
		
	add_child(preview)
	preview.global_position = target.global_position
	
	while not preview.get_openned_ways()[Utils.dir_to_int(-direction)]:
		preview.quarter_rotation = posmod(preview.quarter_rotation + 1, 4)
	
	var overlay: ShaderMaterial = ShaderMaterial.new()
	overlay.shader = HIGHLIGHT
	preview.mesh_instance.material_overlay = overlay
	player.start_construction(target, direction)


func handle_direction(new_direction: Vector2i) -> void:
	if not player.is_building or player.is_moving or not is_instance_valid(preview) or preview.is_rotating:
		return
	if new_direction == direction:
		confirm(true)
	elif new_direction == -direction:
		confirm(false)


func rotate_preview(turn: int = 1) -> void:
	if not player.is_building or player.is_moving or not is_instance_valid(preview) or preview.is_rotating or turn == 0:
		return
		
	turn = 1 if turn > 0 else -1
	var entrance: int = Utils.dir_to_int(-direction)
	for steps: int in range(1, 5):
		var next_rotation: int = posmod(preview.quarter_rotation + steps * turn, 4)
		if preview.room.get_openned_ways(next_rotation)[entrance]:
			await preview.animate_quarter_rotation(next_rotation, steps * turn, 0.2)
			player.construction_state_changed.emit()
			return


func confirm(advance: bool = true) -> void:
	var built_cell: Cell = _commit_preview()
	if built_cell == null:
		return
	player.finish_construction(built_cell, advance)
	message_changed.emit("Sala fijada. Avanzas hacia ella." if advance else "Sala fijada. Regresas a la sala anterior.")
	cell_built.emit(built_cell)


func confirm_for_ranged() -> Cell:
	var built_cell: Cell = _commit_preview()
	if built_cell == null:
		return null
	player.finish_ranged_construction()
	message_changed.emit("Sala fijada. Resuelve el ataque a distancia antes del primer asalto.")
	cell_built.emit(built_cell)
	return built_cell


func _commit_preview() -> Cell:
	if not player.is_building or player.is_moving or not is_instance_valid(preview) or not is_instance_valid(target):
		return null
	if preview.is_rotating:
		return null
		
	var room: Dictionary = level.metadata.rooms[room_roll]
	# Unlimited rooms do not need appearance or consumption bookkeeping.
	if int(room.get("count", 0)) > 0:
		room["used"] = int(room.get("used", 0)) + 1
		if preview.room_content == RoomCatalog.RoomContent.MONSTER or RoomCatalog.is_automatically_consumed(preview.room_content):
			room["consumed"] = int(room.get("consumed", 0)) + 1
			
	target.initialize(preview.index, preview.quarter_rotation, true, level.metadata.theme)
	target.room_content = preview.room_content
	target.room_roll = room_roll
	target.monster_roll = monster_roll
	
	# Commit the exact occupant shown in the preview; never roll a second time.
	target.monster = preview.monster
	if preview.monster != null and monster_roll >= 2:
		var monster_entry: Dictionary = level.metadata.monsters[monster_roll]
		monster_entry.used = monster_entry.get("used", 0) + 1
		
	var built_cell: Cell = target
	preview.queue_free()
	preview = null
	target = null
	return built_cell
