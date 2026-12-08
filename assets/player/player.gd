class_name Player
extends Node3D

signal cell_changed(cell: Cell)
signal movement_state_changed()
signal ring_collected(cell: Cell)
signal exit_locked(cell: Cell)
signal dungeon_completed()
signal encounter_defeated(cell: Cell)
signal construction_requested(direction: Vector2i)
signal construction_direction_requested(direction: Vector2i)
signal construction_rotation_requested(turn: int)
signal construction_state_changed()
signal construction_midpoint_reached()
signal construction_retry_requested(direction: Vector2i)
signal chest_opened(cell: Cell, object_index: int)
signal healing_pool_drunk(cell: Cell)
signal room_inventory_changed(cell: Cell)
signal sandals_activated()
signal escape_requested()
signal forced_retreat_requested()

var _control_action_frames: Dictionary = {}
var escape_confirmation_pending: bool = false
var _escape_generation: int = -1
var _escape_round: int = -1
var _escape_health: int = -1
var _escape_enemy_health: int = -1
var _escape_had_bear: bool = false


@onready var combat: CombatEncounter = %CombatEncounter


var inventory: Array:
	get: return Game.character.inventory

var combat_direction: Vector2i = Vector2i.ZERO
var _encounter_cell: Cell
var _approaching_encounter: bool = false
var ranged_roll_pending: bool = false
var ranged_equipment_locked: bool = false
var monster_travel_pending: bool = false
var monster_environment_retry: Callable
var monster_environment_resume: Callable
var equipment_dice_trays: Array[DiceTray] = []
var _encounter_initial_health: int = -1
var _auto_first_round: bool = false
var trap_roll_pending: bool = false
var environment_message: String = ""
var _trap_rolling: bool = false
var _trap_cell: Cell
var _trap_tray: DiceTray
var luck: LuckPendant
var health_potion: HealthPotion
var invisibility_cloak: InvisibilityCloak
var magic_ring: MagicRing
var ring_roll_pending: bool = false
var _trap_luck_checked: bool = false
var _rockfall_damage: bool = false
var _rockfall_returning: bool = false
var _rockfall_landing: Cell
var _rockfall_generation: int = 0
var _visited_cells: Array[Cell] = []
var _start_cell: Cell
var _rescue_generation: int = 0
var chest_roll_pending: bool = false
var _chest_cell: Cell
var _loot_is_chest: bool = true
var ranged_loot_cell: Cell
var _ranged_loot_origin: Cell
var _chest_awaiting_start: bool = false

var is_dead: bool:
	get:
		return combat != null and combat.health <= 0

var is_building: bool = false
var is_drawing_room: bool = false
var construction_direction: Vector2i = Vector2i.ZERO
var is_completed: bool = false

var level: Level
var current_cell: Cell
var grid_position: Vector2i = Vector2i.ZERO

@export var walk_speed: float = 10.0

var is_moving: bool = false:
	set(value):
		if is_moving == value:
			return
		is_moving = value
		movement_state_changed.emit()
var direction: Vector2i = Vector2i.ZERO
var _destination: Vector2i = Vector2i.ZERO
var _destination_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	dungeon_completed.connect(_on_completed_bear_departure)


func _on_completed_bear_departure() -> void:
	Game.release_bear("El Oso leal se marcha tras completar la mazmorra.")


func initialize(new_level: Level, start_position: Vector2i = Vector2i.ZERO) -> void:
	level = new_level
	grid_position = start_position
	_start_cell = new_level.cells[start_position]
	# A fresh dungeon attempt restores once-per-dungeon archetype abilities.
	Game.character["beer_flask_used"] = false
	Game.character["brewer_fury_used"] = false
	Game.character["war_cry_used"] = false
	Game.character["sorceress_bolts_left"] = 3
	Game.character["mage_spell_chosen"] = false
	Game.character["mage_spell_options"] = []
	combat.defeat_rescue = _try_magic_sandals
	Game.equipment_change_guard = can_change_equipment
	Game.combat_active_query = _is_combat_active
	
	combat.finished.connect(_on_combat_finished)
	combat.changed.connect(_store_encounter_health)
	ranged_roll_pending = false
	ranged_equipment_locked = false
	monster_travel_pending = false
	_encounter_initial_health = -1
	_auto_first_round = false
	combat_direction = Vector2i.ZERO
	construction_direction = Vector2i.ZERO
	_encounter_cell = null
	_approaching_encounter = false
	trap_roll_pending = false
	_trap_luck_checked = false
	_trap_rolling = false
	_trap_cell = null
	_rockfall_damage = false
	_rockfall_returning = false
	_rockfall_landing = null
	_rockfall_generation += 1
	chest_roll_pending = false
	_chest_cell = null
	ranged_loot_cell = null
	_ranged_loot_origin = null
	_chest_awaiting_start = false
	environment_message = ""
	is_moving = false
	is_building = false
	is_drawing_room = false
	current_cell = level.cells[grid_position]
	level.current_cell = current_cell
	global_position = current_cell.global_position
	_visited_cells.clear()
	_visited_cells.append(current_cell)
	_destination = grid_position
	_destination_position = global_position
	
	cell_changed.emit(current_cell)


func is_walking() -> bool:
	return is_moving and not is_dead and not global_position.is_equal_approx(_destination_position)


func _process(delta: float) -> void:
	if _approaching_encounter and not is_moving and not is_dead:
		_try_begin_encounter()
		return
	if not is_moving or is_dead:
		return
		
	global_position = global_position.move_toward(_destination_position, maxf(walk_speed, 0.1) * delta)
	if not global_position.is_equal_approx(_destination_position):
		return
	
	global_position = _destination_position
	_finish_arrival()


func _finish_arrival() -> void:
	is_moving = false
	
	if is_drawing_room:
		construction_midpoint_reached.emit()
		return
		
	if is_building:
		construction_state_changed.emit()
		return
		
	if _approaching_encounter:
		_try_begin_encounter()
		return
		
	var entered: bool = grid_position != _destination
	grid_position = _destination
	current_cell = level.cells[grid_position]
	level.current_cell = current_cell
	if entered:
		_visited_cells.append(current_cell)
		environment_message = ""
	if _rockfall_returning:
		_rockfall_returning = false
		cell_changed.emit(current_cell)
		_queue_rockfall_damage()
		return
		
	var collected_ring: bool = _collect_ring()
	cell_changed.emit(current_cell)
	if collected_ring and is_instance_valid(magic_ring):
		magic_ring.begin_arrival(entered)
		return
	_resolve_arrival_contents(entered)


func _resolve_arrival_contents(entered: bool) -> void:
	var rescue_generation: int = _rescue_generation
	if entered:
		_apply_cell_content()
	if rescue_generation != _rescue_generation:
		return
		
	if is_dead or trap_roll_pending:
		return
		
	if current_cell.treasures_remaining > 0:
		open_monster_treasures()
		return
	if current_cell.is_exit and Game.character.has_ring and current_cell.dragon_cleared:
		dungeon_completed.emit()


#region room inventory


func request_escape() -> bool:
	if not combat.active or not can_change_equipment() or monster_travel_pending or combat.enemy_health <= 0:
		return false
	if int(Game.character.get("archetype", -1)) == 9:
		# Lock reentrant action callbacks while resolving, without opening a modal.
		escape_confirmation_pending = true
		combat.escape()
		cancel_escape()
		return not combat.active
	escape_confirmation_pending = true
	_escape_generation = combat.generation
	_escape_round = combat.round_number
	_escape_health = combat.health
	_escape_enemy_health = combat.enemy_health
	_escape_had_bear = Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR)
	construction_state_changed.emit()
	escape_requested.emit()
	return true


func escape_request_is_current() -> bool:
	return escape_confirmation_pending and combat.active and not is_dead and not is_completed and not is_moving and not _approaching_encounter and not monster_travel_pending and not combat.round_pending and not combat.healing_roll_pending and not combat.cloak_roll_pending and combat.generation == _escape_generation and combat.round_number == _escape_round and combat.health == _escape_health and combat.enemy_health == _escape_enemy_health and Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR) == _escape_had_bear


func cancel_escape() -> void:
	if not escape_confirmation_pending:
		return
	escape_confirmation_pending = false
	construction_state_changed.emit()


func confirm_escape() -> bool:
	var valid_request: bool = escape_request_is_current()
	cancel_escape()
	if not valid_request or not can_change_equipment() or monster_travel_pending:
		return false
	combat.escape()
	return not combat.active


func is_fighting_dragon() -> bool:
	return combat.enemy != null and (combat.enemy.texture_path == str(MonsterCatalog.types[0][4]) or (is_instance_valid(_encounter_cell) and ((_encounter_cell.is_exit and not _encounter_cell.dragon_cleared) or is_instance_valid(_encounter_cell.dragon_origin))))


func remove_monster_with_cloak() -> bool:
	if not combat.active or not can_change_equipment() or monster_travel_pending or is_fighting_dragon():
		return false
	if not is_instance_valid(_encounter_cell) or _encounter_cell.get_encounter() != combat.enemy:
		return false
	# The fleeing monster grants no death token, loot, healing or kill counters.
	_encounter_cell.monster = null
	_encounter_cell.monster_health = -1
	_encounter_cell.monster_entry_pending = false
	_encounter_cell.treasures_remaining = 0
	if _encounter_cell.room_content == RoomCatalog.RoomContent.MONSTER:
		_encounter_cell.room_content = RoomCatalog.RoomContent.EMPTY
	_encounter_initial_health = -1
	_auto_first_round = false
	return combat.disengage_with_cloak()


func _is_combat_active() -> bool:
	return is_inside_tree() and is_instance_valid(combat) and combat.active


func can_change_equipment() -> bool:
	if not is_inside_tree() or get_tree().paused or is_dead or is_completed:
		return false
	if ranged_equipment_locked or ring_roll_pending or escape_confirmation_pending or is_moving or _approaching_encounter or is_building or is_drawing_room or ranged_roll_pending or trap_roll_pending or chest_roll_pending or combat.round_pending or combat.healing_roll_pending or combat.cloak_roll_pending:
		return false
	for tray: DiceTray in equipment_dice_trays:
		if is_instance_valid(tray) and tray.busy:
			return false
	return true


func can_interact_room_inventory() -> bool:
	return is_at_room_center() and not chest_roll_pending


func is_at_room_center() -> bool:
	return is_inside_tree() and not ring_roll_pending and not get_tree().paused and is_instance_valid(current_cell) and current_cell.is_revealed and not is_moving and not _approaching_encounter and not is_building and not is_drawing_room and not is_dead and not is_completed and not trap_roll_pending and not ranged_roll_pending and not combat.active and not combat.round_pending and not combat.healing_roll_pending and not combat.cloak_roll_pending and global_position.distance_to(current_cell.global_position) < 0.01


func war_cry_rejection_reason() -> String:
	if int(Game.character.get("archetype", -1)) != 5:
		return "Esta habilidad pertenece a la Humana · Guerrera."
	if not can_change_equipment() or monster_travel_pending or combat.opening_shot_pending:
		return "Debes estar parada y sin acciones ni tiradas pendientes."
	if not combat.active or combat.enemy == null or combat.enemy_health <= 0:
		return "Debes estar al inicio o entre asaltos de un combate."
	if combat.war_cry_armed:
		return "El Grito de guerra ya está preparado para el siguiente asalto."
	if bool(Game.character.get("war_cry_used", false)):
		return "Ya has usado el Grito de guerra en esta mazmorra."
	return ""


func use_war_cry() -> bool:
	var reason: String = war_cry_rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes usar el Grito de guerra: " + reason, Log.GOLD))
		return false
	Game.character["war_cry_used"] = true
	combat.war_cry_armed = true
	combat.summary = "Grito de guerra preparado: la suma de tus dados del siguiente asalto se duplica, sin duplicar los bonos."
	Log.info(Log.paint(combat.summary + " Uso gastado en esta mazmorra.", Log.GOLD))
	combat.changed.emit()
	return true


func brewer_fury_rejection_reason() -> String:
	if int(Game.character.get("archetype", -1)) != 2:
		return "Esta habilidad pertenece al Enano · Cervecero."
	if not can_change_equipment() or monster_travel_pending or combat.opening_shot_pending:
		return "Debes estar parado y sin acciones ni tiradas pendientes."
	if not combat.active or combat.enemy == null or combat.enemy_health <= 0:
		return "Debes estar en combate contra un monstruo."
	if not is_instance_valid(_encounter_cell) or _encounter_cell.get_encounter() != combat.enemy:
		return "El monstruo de este encuentro ya no está disponible."
	if is_fighting_dragon():
		return "La Furia del Cervecero no funciona contra el dragón."
	if bool(Game.character.get("brewer_fury_used", false)):
		return "Ya has usado la Furia del Cervecero en esta mazmorra."
	return ""


func use_brewer_fury() -> bool:
	var reason: String = brewer_fury_rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes usar Furia: " + reason, Log.GOLD))
		return false
	return combat.resolve_brewer_fury()


func beer_flask_rejection_reason() -> String:
	if int(Game.character.get("archetype", -1)) != 1:
		return "Esta habilidad pertenece a la Mediana · Tabernera."
	if not can_change_equipment() or monster_travel_pending:
		return "Debes estar parada y sin acciones ni tiradas pendientes."
	if not combat.active and not is_at_room_center():
		return "Debes estar en el centro de tu sala o entre asaltos de un combate."
	if bool(Game.character.get("beer_flask_used", false)):
		return "Ya has usado el frasco en esta mazmorra."
	if combat.health >= int(Game.character.max_health):
		return "Ya tienes la salud completa. Conservas el uso del frasco."
	return ""


func drink_beer_flask() -> bool:
	var reason: String = beer_flask_rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes beber del frasco de cerveza: " + reason, Log.GOLD))
		return false
	var before: int = combat.health
	# Commit before health_changed/stats/UI callbacks to prevent double activation.
	Game.character["beer_flask_used"] = true
	combat.health = int(Game.character.max_health)
	combat.summary = "Frasco de cerveza: recuperas %d de salud (%d/%d). Uso gastado en esta mazmorra." % [combat.health - before, combat.health, int(Game.character.max_health)]
	if not combat.active:
		environment_message = combat.summary
	Log.info("%s: recuperas %s de salud (%d/%d). Uso gastado en esta mazmorra." % [Log.paint("Frasco de cerveza", Log.GOLD), Log.paint(str(combat.health - before), Log.GREEN), combat.health, int(Game.character.max_health)])
	Game.events.stats_changed.emit()
	combat.changed.emit()
	return true


func can_drink_healing_pool() -> bool:
	return is_at_room_center() and can_change_equipment() and not monster_travel_pending and not current_cell.is_rockfall and current_cell.room.type != RoomCatalog.RoomType.BLOCK and level.cells.get(grid_position) == current_cell and current_cell.room_content == RoomCatalog.RoomContent.HEALING_POOL and not current_cell.healing_pool_used and current_cell.get_encounter() == null and combat.health < int(Game.character.max_health)


func drink_healing_pool() -> bool:
	if not can_drink_healing_pool():
		var reason: String = "Debes estar parado en una poza, sin monstruos ni acciones pendientes."
		if is_instance_valid(current_cell) and current_cell.healing_pool_used:
			reason = "Esta poza está agotada."
		elif combat.health >= int(Game.character.max_health):
			reason = "Ya tienes la salud completa. La poza no se gasta."
		Log.reject(Log.paint("No puedes beber de la poza: " + reason, Log.GOLD))
		return false
	var before: int = combat.health
	# Commit the one-use token before publishing any stats or UI signals.
	current_cell.healing_pool_used = true
	if level.metadata.rooms.has(current_cell.room_roll):
		var entry: Dictionary = level.metadata.rooms[current_cell.room_roll]
		if int(entry.get("count", 0)) > 0:
			entry["consumed"] = int(entry.get("consumed", 0)) + 1
	combat.health = int(Game.character.max_health)
	environment_message = "Poza curativa: bebes y recuperas %d de salud (%d/%d). La poza queda agotada." % [combat.health - before, combat.health, int(Game.character.max_health)]
	combat.summary = environment_message
	Log.info("Poza curativa: bebes y recuperas %s de salud (%d/%d). La poza queda agotada." % [Log.paint(str(combat.health - before), Log.GREEN), combat.health, int(Game.character.max_health)])
	Game.events.stats_changed.emit()
	healing_pool_drunk.emit(current_cell)
	construction_state_changed.emit()
	return true


func can_drop_object(index: int) -> bool:
	if index == ObjectCatalog.Objects.RING:
		return false
	if index == ObjectCatalog.Objects.LOYAL_BEAR:
		return Game.has_object(index) and can_change_equipment() and not monster_travel_pending and (combat.active or can_interact_room_inventory())
	return can_interact_room_inventory() and can_change_equipment() and index in inventory and current_cell.room_inventory.size() < Cell.INVENTORY_CAPACITY


func drop_object(index: int) -> bool:
	if not can_drop_object(index):
		return false
	if index == ObjectCatalog.Objects.LOYAL_BEAR:
		var released: bool = Game.release_bear("Has despedido al Oso leal. Se marcha y pierdes su dado extra.")
		if released:
			Game.events.action_sound_requested.emit(&"object_move")
		return released
	if not Game.remove_object(index):
		return false
	current_cell.room_inventory.append(index)
	Game.events.action_sound_requested.emit(&"object_move")
	room_inventory_changed.emit(current_cell)
	_set_chest_message("Has dejado %s en la sala." % ObjectCatalog.get_object_by_index(index).name, Log.MUTED)
	return true


func teleport_rejection_reason(target: Cell) -> String:
	var spell_reason: String = Game.spell_rejection_reason(ObjectCatalog.Objects.TELEPORT_CRYSTAL)
	if not spell_reason.is_empty():
		return spell_reason
	if not can_change_equipment() or not can_interact_room_inventory() or monster_travel_pending:
		return "Debes estar parado en el centro de tu sala, fuera del combate y sin acciones ni tiradas pendientes."
	if ObjectCatalog.Objects.TELEPORT_CRYSTAL not in inventory:
		return "El cristal no está en tu inventario."
	if not is_instance_valid(target) or not is_instance_valid(level) or level.cells.get(target.grid_position) != target:
		return "Selecciona una casilla de la mazmorra."
	var displacement: Vector2i = target.grid_position - grid_position
	var distance: int = absi(displacement.x) + absi(displacement.y)
	if distance < 1 or distance > 5:
		return "El destino debe estar a 1–5 casillas, sumando horizontal y vertical."
	if target.is_rockfall or target.room.type == RoomCatalog.RoomType.BLOCK:
		return "No puedes llegar a una casilla bloqueada o derrumbada."
	if target.is_exit and not Game.character.has_ring:
		return "Necesitas el anillo para acceder a la salida."
	if target.get_encounter() != null:
		return "El destino debe estar libre de monstruos."
	return ""


func use_teleport_crystal(target: Cell) -> bool:
	var reason: String = teleport_rejection_reason(target)
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes usar el Cristal de teletransporte: %s" % reason, Log.GOLD))
		return false
	if not Game.remove_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL):
		return false
	Game.events.action_sound_requested.emit(&"magic")
	var origin: Vector2i = grid_position
	var created_cross: bool = not target.is_revealed
	if created_cross:
		# Preserve content, loot and special flags; no construction or quota roll.
		target.index = RoomCatalog.RoomType.INTERSECTION
		target.quarter_rotation = 0
		target.is_revealed = true
	direction = Vector2i.ZERO
	combat_direction = Vector2i.ZERO
	construction_direction = Vector2i.ZERO
	_destination = target.grid_position
	_destination_position = target.global_position
	Log.info("Usas %s: saltas de %s a %s%s. El cristal se consume." % [Log.paint("Cristal de teletransporte", Log.GOLD), Log.paint(str(origin), Log.GOLD), Log.paint(str(_destination), Log.GOLD), "; creas un cruce revelado (tipo 4)" if created_cross else ""])
	# Clear selection through the normal movement signal, then arrive instantly.
	is_moving = true
	global_position = _destination_position
	_finish_arrival()
	return true


func drink_strength_potion() -> bool:
	if not can_change_equipment() or monster_travel_pending or not combat.active or combat.health <= 0 or combat.enemy_health <= 0:
		Log.reject(Log.paint("Solo puedes beber la poción de fuerza al comienzo o entre asaltos de un combate, sin acciones ni tiradas pendientes.", Log.GOLD))
		return false
	if ObjectCatalog.Objects.STRENGTH_POTION not in inventory:
		Log.reject(Log.paint("No tienes una poción de fuerza.", Log.GOLD))
		return false
	if not Game.remove_object(ObjectCatalog.Objects.STRENGTH_POTION):
		return false
	combat.strength_dice += 1
	Game.events.action_sound_requested.emit(&"potion")
	combat.summary = "Poción de fuerza: tirarás %dd6 durante el resto de este combate." % combat.player_dice_count
	Log.info(Log.paint(combat.summary + " Se consume. Su efecto es compatible con otras pociones.", Log.GOLD))
	combat.changed.emit()
	return true


func drink_fury_potion() -> bool:
	if not can_change_equipment() or monster_travel_pending or not combat.active or combat.health <= 0 or combat.enemy_health <= 0:
		Log.reject(Log.paint("Solo puedes beber la poción de furia al comienzo o entre asaltos de un combate, sin acciones ni tiradas pendientes.", Log.GOLD))
		return false
	if ObjectCatalog.Objects.FURY_POTION not in inventory:
		Log.reject(Log.paint("No tienes una poción de furia.", Log.GOLD))
		return false
	if combat.fury_active:
		Log.reject(Log.paint("La furia ya está activa en este combate. Conservas la poción.", Log.GOLD))
		return false
	if not Game.remove_object(ObjectCatalog.Objects.FURY_POTION):
		return false
	combat.fury_active = true
	Game.events.action_sound_requested.emit(&"potion")
	combat.summary = "Poción de furia: +4 al bono de combate durante el resto de este combate."
	Log.info(Log.paint(combat.summary + " Se consume. Compatible con otras pociones.", Log.GOLD))
	Game.events.stats_changed.emit()
	combat.changed.emit()
	return true


func drink_dragon_scent_potion() -> bool:
	if not can_change_equipment() or monster_travel_pending or not combat.active or combat.health <= 0 or combat.enemy_health <= 0:
		Log.reject(Log.paint("Solo puedes beber la poción de olor a dragón al comienzo o entre asaltos de un combate, sin acciones ni tiradas pendientes.", Log.GOLD))
		return false
	if ObjectCatalog.Objects.DRAGON_SCENT_POTION not in inventory:
		Log.reject(Log.paint("No tienes una poción de olor a dragón.", Log.GOLD))
		return false
	if combat.enemy_bonus <= 0:
		Log.reject(Log.paint("El monstruo no tiene una bonificación positiva que anular. Conservas la poción.", Log.GOLD))
		return false
	if not Game.remove_object(ObjectCatalog.Objects.DRAGON_SCENT_POTION):
		return false
	combat.dragon_scent_active = true
	Game.events.action_sound_requested.emit(&"potion")
	combat.summary = "Poción de olor a dragón: bono enemigo anulado durante el resto de este combate."
	Log.info(Log.paint(combat.summary + " Se consume. Compatible con otras pociones.", Log.GOLD))
	combat.changed.emit()
	return true


func pick_up_room_object(index: int) -> bool:
	if not can_interact_room_inventory() or index not in current_cell.room_inventory:
		return false
	if index != ObjectCatalog.Objects.LOYAL_BEAR and inventory.size() >= Game.INVENTORY_CAPACITY:
		_set_chest_message("Inventario lleno. El objeto permanece en la sala.", Log.GOLD, true)
		return false
	if Game.has_object(index):
		_set_chest_message("Ya tienes este objeto. Permanece en la sala.", Log.GOLD, true)
		return false
	if ObjectCatalog.get_object_by_index(index) == null or not Game.add_object(index):
		return false
	current_cell.room_inventory.erase(index)
	Game.events.action_sound_requested.emit(&"object_move")
	room_inventory_changed.emit(current_cell)
	_set_chest_message("Has recogido %s." % ObjectCatalog.get_object_by_index(index).name, Log.GREEN)
	Game.try_auto_equip(index)
	_resume_monster_treasures()
	return true


#endregion


#region chests


func _chest_context_valid() -> bool:
	if not is_at_room_center() or not is_instance_valid(_chest_cell):
		return false
	if is_instance_valid(ranged_loot_cell):
		return not _loot_is_chest and _chest_cell == ranged_loot_cell and current_cell == _ranged_loot_origin and ranged_loot_cell.is_revealed and ranged_loot_cell.get_encounter() == null and ranged_loot_cell.treasures_remaining > 0
	return _chest_cell == current_cell and current_cell.monster == null and (current_cell.room_content == RoomCatalog.RoomContent.TREASSURE if _loot_is_chest else current_cell.treasures_remaining > 0)


func open_ranged_treasures(target: Cell) -> bool:
	if not can_interact_room_inventory() or not is_instance_valid(target) or not target.is_revealed or target.get_encounter() != null or target.treasures_remaining <= 0:
		return false
	_loot_is_chest = false
	ranged_loot_cell = target
	_ranged_loot_origin = current_cell
	_chest_cell = target
	chest_roll_pending = true
	_chest_awaiting_start = true
	_set_chest_message("Tesoro del monstruo: tirando 2d6 (fila, columna)…")
	# Finish dispatching the impact result before listening for treasure dice.
	_start_ranged_treasure_roll.call_deferred(target)
	return true


func _start_ranged_treasure_roll(target: Cell) -> void:
	if chest_roll_pending and _chest_awaiting_start and ranged_loot_cell == target:
		_request_chest_roll()


func can_open_chest() -> bool:
	return can_interact_room_inventory() and current_cell.room_content == RoomCatalog.RoomContent.TREASSURE and current_cell.monster == null and is_instance_valid(_trap_tray) and not _trap_tray.busy


func open_chest() -> bool:
	if not can_open_chest():
		_set_chest_message("No puedes abrir el cofre: debes estar parado en su sala, sin monstruos ni acciones o tiradas pendientes.", Log.GOLD, true)
		return false
		
	if current_cell.room_inventory.size() >= Cell.INVENTORY_CAPACITY:
		_set_chest_message("La sala está llena. Recoge un objeto antes de abrir el cofre.", Log.GOLD, true)
		return false
		
	_loot_is_chest = true
	_chest_cell = current_cell
	chest_roll_pending = true
	
	# Preserve a previously determined reward if the inventory filled during its roll.
	if _chest_cell.chest_object_index in ObjectCatalog.get_basic_object_indices():
		return _claim_chest_object(_chest_cell.chest_object_index)
		
	_chest_cell.chest_object_index = -1
	_set_chest_message("Cofre: tirando 2d6 (fila, columna)…")
	return _request_chest_roll()


func _resume_monster_treasures() -> void:
	if is_inside_tree() and is_instance_valid(current_cell) and current_cell.treasures_remaining > 0:
		open_monster_treasures()


func open_monster_treasures() -> bool:
	if not can_interact_room_inventory() or current_cell.treasures_remaining <= 0:
		return false
	if not is_instance_valid(_trap_tray) or _trap_tray.busy:
		return false
	_loot_is_chest = false
	_chest_cell = current_cell
	chest_roll_pending = true
	_set_chest_message("Tesoro del monstruo: tirando 2d6 (fila, columna)…")
	return _request_chest_roll()


func _object_exists_in_dungeon(index: int, own_reservation: Cell = null) -> bool:
	# The collapse is an event, not an item. Consumed objects leave no history lock.
	if index == ObjectCatalog.Objects.ROCK_TRAP:
		return false
	if Game.has_object(index):
		return true
	for cell: Cell in level.cells.values():
		if index in cell.room_inventory:
			return true
		if cell != own_reservation and cell.chest_object_index == index:
			return true
		if index == ObjectCatalog.Objects.RING and cell.has_ring:
			return true
	return false


func _next_available_chest_object(index: int) -> int:
	var basic: Array[int] = ObjectCatalog.get_basic_object_indices()
	var start: int = basic.find(index)
	if start < 0:
		return -1
	for offset: int in range(basic.size()):
		var candidate: int = basic[(start + offset) % basic.size()]
		if not _object_exists_in_dungeon(candidate, _chest_cell):
			return candidate
	return -1


func _has_unowned_chest_object() -> bool:
	for index: int in ObjectCatalog.get_basic_object_indices():
		if not _object_exists_in_dungeon(index, _chest_cell):
			return true
			
	return false


func _request_chest_roll() -> bool:
	if not chest_roll_pending:
		return false
		
	if not _chest_context_valid():
		cancel_chest_roll()
		return false
		
	if _chest_cell.room_inventory.size() >= Cell.INVENTORY_CAPACITY or not _has_unowned_chest_object():
		cancel_chest_roll("No hay espacio en la sala para otro objeto.", true)
		return false
		
	if not is_instance_valid(_trap_tray) or _trap_tray.busy or not _trap_tray.configure_result(DiceTray.ResultFormat.OBJECT):
		cancel_chest_roll("No se pudo preparar la tirada. Puedes volver a abrir el cofre.", true)
		return false
		
	_trap_tray.show()
	_trap_tray.values_label.tooltip_text = "Tesoro: primer dado = fila; segundo dado = columna. Sin bonos."
	_chest_awaiting_start = false
	if not _trap_tray.request_roll(2):
		cancel_chest_roll("No se pudo tirar. Puedes volver a abrir el cofre.", true)
		return false
		
	return true


func _on_chest_result(values: Array[int]) -> void:
	if not chest_roll_pending or _chest_awaiting_start:
		return
		
	if not _chest_context_valid():
		cancel_chest_roll()
		return
		
	if values.size() != 2 or values[0] < 1 or values[0] > 6 or values[1] < 1 or values[1] > 6:
		cancel_chest_roll("No se pudo leer el tesoro. Vuelve a intentarlo.", true)
		return
	
	Log.info("%s · 2d6: fila %s, columna %s." % [Log.paint("Cofre" if _loot_is_chest else "Botín", Log.GOLD), Log.paint(str(values[0]), Log.BLUE), Log.paint(str(values[1]), Log.BLUE)])
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_vector(Vector2i(values[0], values[1]))
	if definition == null:
		cancel_chest_roll("El objeto no está en el catálogo.", true)
		return
	_claim_chest_object(definition.object)


func _claim_chest_object(index: int) -> bool:
	if not chest_roll_pending or not _chest_context_valid():
		return false
	var rolled_index: int = index
	index = _next_available_chest_object(index)
	if index < 0:
		cancel_chest_roll("No hay objetos disponibles en la tabla básica de 36.", true)
		return false
	var replacement_message: String = ""
	if index != rolled_index:
		replacement_message = "%s ya existe en la mazmorra. Siguiente resultado básico disponible: %s. " % [ObjectCatalog.get_object_by_index(rolled_index).name, ObjectCatalog.get_object_by_index(index).name]
	if index == ObjectCatalog.Objects.ROCK_TRAP:
		_resolve_rockfall()
		if not replacement_message.is_empty():
			Log.info(Log.paint(replacement_message, Log.GOLD))
		return true
	# Reserve the resolved item, not the duplicate, if space disappears before delivery.
	_chest_cell.chest_object_index = index
	if _chest_cell.room_inventory.size() >= Cell.INVENTORY_CAPACITY:
		cancel_chest_roll("No hay espacio en la sala para otro objeto.", true)
		return false
	var opened_cell: Cell = _chest_cell
	opened_cell.room_inventory.append(index)
	opened_cell.chest_object_index = -1
	if _loot_is_chest:
		opened_cell.room_content = RoomCatalog.RoomContent.EMPTY
		if level.metadata.rooms.has(opened_cell.room_roll):
			var entry: Dictionary = level.metadata.rooms[opened_cell.room_roll]
			if int(entry.get("count", 0)) > 0:
				entry["consumed"] = int(entry.get("consumed", 0)) + 1
	else:
		opened_cell.treasures_remaining -= 1
	Game.events.action_sound_requested.emit(&"object_move")
	if not _loot_is_chest and opened_cell.treasures_remaining > 0:
		room_inventory_changed.emit(opened_cell)
		_set_chest_message(replacement_message + "%s cae en la sala. Tirando el siguiente tesoro…" % ObjectCatalog.get_object_by_index(index).name)
		return _request_chest_roll()
	chest_roll_pending = false
	_chest_cell = null
	ranged_loot_cell = null
	_ranged_loot_origin = null
	_chest_awaiting_start = false
	if _loot_is_chest:
		chest_opened.emit(opened_cell, index)
	room_inventory_changed.emit(opened_cell)
	if opened_cell == current_cell:
		cell_changed.emit(opened_cell)
	_set_chest_message(replacement_message + "%s ha caído en la sala." % ObjectCatalog.get_object_by_index(index).name)
	if current_cell.is_exit and Game.character.has_ring and current_cell.dragon_cleared:
		dungeon_completed.emit()
	return true


func _set_chest_message(message: String, tint: String = Log.GOLD, rejected: bool = false) -> void:
	if rejected:
		Log.reject(Log.paint(message, tint))
	else:
		Log.info(Log.paint(message, tint))
	environment_message = message
	combat.summary = message
	combat.changed.emit()


func cancel_chest_roll(message: String = "", rejected: bool = false) -> void:
	if not chest_roll_pending:
		return
	
	chest_roll_pending = false
	_chest_cell = null
	ranged_loot_cell = null
	_ranged_loot_origin = null
	_chest_awaiting_start = false
	if is_instance_valid(_trap_tray) and _trap_tray.is_inside_tree():
		_trap_tray.cancel_roll()
	if not message.is_empty():
		_set_chest_message(message, Log.GOLD, rejected)
	else:
		construction_state_changed.emit()


func _on_chest_failed(reason: String) -> void:
	if chest_roll_pending:
		cancel_chest_roll("Tirada interrumpida: %s El cofre sigue cerrado." % reason, true)


func _on_chest_cancelled() -> void:
	if chest_roll_pending:
		cancel_chest_roll("Tirada cancelada. El cofre sigue cerrado.")


#endregion


#region traps


func _previous_safe_visited_cell() -> Cell:
	for step: int in range(_visited_cells.size() - 1, -1, -1):
		var cell: Cell = _visited_cells[step]
		if is_instance_valid(cell) and cell != current_cell and cell.is_revealed and cell.room != null and cell.room.type != RoomCatalog.RoomType.BLOCK:
			return cell
	return null


func _resolve_rockfall() -> void:
	var collapsed: Cell = _chest_cell
	var was_chest: bool = _loot_is_chest
	var occupied: bool = collapsed == current_cell
	var retreat: Cell = _previous_safe_visited_cell() if occupied else null
	if was_chest and level.metadata.rooms.has(collapsed.room_roll):
		var entry: Dictionary = level.metadata.rooms[collapsed.room_roll]
		if int(entry.get("count", 0)) > 0:
			entry["consumed"] = int(entry.get("consumed", 0)) + 1
	# Clear the loot context before cancelling the tray's synchronous signals.
	if occupied:
		trap_roll_pending = true
		_trap_luck_checked = false
		_rockfall_damage = true
		_rockfall_landing = retreat if retreat != null else current_cell
		_trap_cell = collapsed
		_trap_rolling = false
	cancel_chest_roll()
	collapsed.collapse_by_rocks()
	Game.events.action_sound_requested.emit(&"rocks")
	if occupied and retreat != null:
		_rockfall_returning = true
		_destination = retreat.grid_position
		_destination_position = retreat.global_position
		is_moving = true
		_set_chest_message("¡Derrumbe! La sala %s queda bloqueada (X). Retrocedes a %s; recibirás 1d6 de daño." % [str(collapsed.grid_position), str(retreat.grid_position)])
	elif occupied:
		_set_chest_message("¡Derrumbe! La sala queda bloqueada (X). No hay otra sala visitada a la que regresar; recibirás 1d6 de daño.")
		_queue_rockfall_damage()
	else:
		_set_chest_message("Derrumbe en %s: la sala queda bloqueada (X). Estás a distancia y no recibes daño." % str(collapsed.grid_position))
	# A collapse ends this room's remaining loot; nothing becomes an inventory item.
	room_inventory_changed.emit(collapsed)
	if was_chest:
		chest_opened.emit(collapsed, ObjectCatalog.Objects.ROCK_TRAP)


func _queue_rockfall_damage() -> void:
	_rockfall_generation += 1
	_request_queued_rockfall_damage.call_deferred(_rockfall_generation)


func _request_queued_rockfall_damage(generation: int) -> void:
	if generation == _rockfall_generation and _rockfall_damage and trap_roll_pending and not _rockfall_returning:
		_request_trap_roll()


func _resolve_rockfall_damage(face: int) -> void:
	if not is_instance_valid(_trap_cell) or not _trap_cell.is_rockfall or not is_instance_valid(_rockfall_landing) or current_cell != _rockfall_landing:
		cancel_trap_roll(true)
		return
	var landing: Cell = _rockfall_landing
	Log.info("Derrumbe · 1d6 de daño: %s." % Log.paint(str(face), Log.BLUE))
	trap_roll_pending = false
	_trap_rolling = false
	_trap_cell = null
	_rockfall_damage = false
	_rockfall_landing = null
	environment_message = "Derrumbe: recibes %d de daño." % face
	var rescue_generation: int = _rescue_generation
	combat.apply_environment_damage(face, environment_message)
	if rescue_generation != _rescue_generation:
		return
	if not is_dead:
		_after_rockfall_damage.call_deferred(landing, _rockfall_generation)


func _after_rockfall_damage(landing: Cell, generation: int) -> void:
	if generation != _rockfall_generation or not is_inside_tree() or is_dead or is_completed or is_moving or current_cell != landing or current_cell.is_rockfall:
		return
	if _collect_ring() and is_instance_valid(magic_ring):
		magic_ring.begin_arrival(true)
		return
	_apply_cell_content()
	if not is_dead and not trap_roll_pending:
		_resume_monster_treasures()
		if current_cell.is_exit and Game.character.has_ring and current_cell.dragon_cleared:
			dungeon_completed.emit()


func bind_trap_dice(tray: DiceTray) -> void:
	if is_instance_valid(_trap_tray):
		return
		
	_trap_tray = tray
	_trap_tray.result_ready.connect(_on_trap_result)
	_trap_tray.roll_failed.connect(_on_trap_failed)
	_trap_tray.roll_cancelled.connect(_on_trap_cancelled)
	_trap_tray.result_ready.connect(_on_chest_result)
	_trap_tray.roll_failed.connect(_on_chest_failed)
	_trap_tray.roll_cancelled.connect(_on_chest_cancelled)
	
	
func _apply_cell_content() -> void:
	var content: RoomCatalog.RoomContent = current_cell.room_content
	if int(Game.character.get("archetype", -1)) == 9 and ((content >= RoomCatalog.RoomContent.SPRING_TRAP and content <= RoomCatalog.RoomContent.FIRE_TRAP) or content == RoomCatalog.RoomContent.PIT):
		environment_message = "Hada: vuelas sobre %s sin sufrir sus efectos." % RoomCatalog.environment_name(content).to_lower()
		combat.summary = environment_message
		Log.info(Log.paint(environment_message, Log.GREEN))
		combat.changed.emit()
		return
	if content >= RoomCatalog.RoomContent.SPRING_TRAP and content <= RoomCatalog.RoomContent.FIRE_TRAP and int(Game.character.equipment.get("shoes", -1)) == ObjectCatalog.Objects.TALKING_BOOTS and ObjectCatalog.Objects.TALKING_BOOTS in inventory:
		environment_message = "Botas parlantes: evitas %s sin daño." % RoomCatalog.environment_name(content).to_lower()
		combat.summary = environment_message
		Log.info(Log.paint(environment_message, Log.GREEN))
		combat.changed.emit()
		return
	if RoomCatalog.requires_environment_roll(content):
		trap_roll_pending = true
		_trap_luck_checked = false
		_trap_cell = current_cell
		_request_trap_roll()
		
	elif content == RoomCatalog.RoomContent.GAS_HAZARD or content == RoomCatalog.RoomContent.ACID_FOG_HAZARD:
		var damage: int = RoomCatalog.get_content_damage(content)
		var hazard_name: String = "Gas" if content == RoomCatalog.RoomContent.GAS_HAZARD else "Niebla ácida"
		environment_message = "%s: recibes %d de daño." % [hazard_name, damage]
		combat.apply_environment_damage(damage, environment_message)
		


func _request_trap_roll() -> void:
	if not trap_roll_pending or _trap_rolling or _rockfall_returning or is_dead:
		return
	if not is_instance_valid(_trap_tray) or _trap_tray.busy:
		_set_trap_retry("No se pudo iniciar la tirada.")
		return
	_trap_tray.show()
	if not _trap_tray.configure_result(DiceTray.ResultFormat.RESULT):
		_set_trap_retry("No se pudo preparar el dado.")
		return
	_trap_tray.values_label.tooltip_text = "Derrumbe: 1d6 de daño directo, sin bonos ni armadura." if _rockfall_damage else "Trampa: 1d6, sin bonos. Con 1 o 2 recibes daño."
	_trap_rolling = true
	environment_message = "Derrumbe: tirando 1d6 de daño…" if _rockfall_damage else "Trampa: tirando 1d6… Con 1 o 2 recibes %d de daño." % RoomCatalog.get_content_damage(_trap_cell.room_content)
	if not _rockfall_damage and _trap_cell.room_content == RoomCatalog.RoomContent.PIT:
		_trap_tray.values_label.tooltip_text = "Foso: 1d6, sin bonos. Con 1 o 2 debes retirarte y perder 1d6 objetos; con 3–6 lo evitas."
		environment_message = "Foso: tirando 1d6… Con 1 o 2 debes retirarte y perder 1d6 objetos; con 3–6 lo evitas."
	if not _rockfall_damage and _trap_cell.room_content == RoomCatalog.RoomContent.VINES:
		_trap_tray.values_label.tooltip_text = "Enredaderas: 1d6 de daño directo al entrar, sin bonos ni armadura."
		environment_message = "Enredaderas: tirando 1d6 de daño…"
	combat.summary = environment_message
	combat.changed.emit()
	if not _trap_tray.request_roll(1):
		_set_trap_retry("No se pudo iniciar la tirada.")


func _on_trap_result(values: Array[int]) -> void:
	if is_instance_valid(luck) and luck.pending and luck.context == "trap":
		return
	if not trap_roll_pending or not _trap_rolling or is_dead:
		return
	if values.size() != 1 or values[0] < 1 or values[0] > 6:
		_set_trap_retry("No se pudo leer el dado.")
		return
	if not is_instance_valid(_trap_cell) or (not _rockfall_damage and _trap_cell != current_cell) or (_rockfall_damage and _rockfall_landing != current_cell):
		cancel_trap_roll(true)
		return
	var threatened: bool = _rockfall_damage or RoomCatalog.environment_kills(_trap_cell.room_content, values[0]) or RoomCatalog.environment_damage(_trap_cell.room_content, values[0]) > 0
	if is_instance_valid(luck) and not _trap_luck_checked and threatened:
		if luck.offer("trap", values, "Deberás retirarte y perder 1d6 objetos si conservas este resultado." if _trap_cell.room_content == RoomCatalog.RoomContent.PIT else "Perderás vida si conservas este resultado.", _on_trap_result):
			_trap_luck_checked = true
			return
	if _rockfall_damage:
		_resolve_rockfall_damage(values[0])
		return
	if not is_instance_valid(_trap_cell) or _trap_cell != current_cell:
		cancel_trap_roll(true)
		return
	var face: int = values[0]
	var is_pit: bool = _trap_cell.room_content == RoomCatalog.RoomContent.PIT
	var is_vines: bool = _trap_cell.room_content == RoomCatalog.RoomContent.VINES
	Log.info("%s · 1d6: %s." % ["Foso" if is_pit else ("Enredaderas" if is_vines else "Trampa"), Log.paint(str(face), Log.BLUE)])
	var damage: int = RoomCatalog.environment_damage(_trap_cell.room_content, face)
	trap_roll_pending = false
	_trap_rolling = false
	_trap_cell = null
	environment_message = "Trampa: sale %d. Recibes %d de daño." % [face, damage] if damage > 0 else "Trampa: sale %d. Evitas el daño." % face
	if is_pit:
		environment_message = "Foso: sale %d. Caes y debes retirarte, perdiendo 1d6 objetos." % face if face <= 2 else "Foso: sale %d. Lo evitas sin daño." % face
		if face <= 2:
			Game.events.action_sound_requested.emit(&"fall")
			combat.summary = environment_message
			Log.info(Log.paint(environment_message, Log.GOLD))
			# Freeze before any new loot subscription; the loss roll uses its own tray.
			forced_retreat_requested.emit()
			combat.changed.emit()
			return
	if is_vines:
		environment_message = "Enredaderas: recibes %d de daño." % damage
	var rescue_generation: int = _rescue_generation
	combat.apply_environment_damage(damage, environment_message)
	if rescue_generation != _rescue_generation:
		return
	# Finish dispatching the 1d6 trap result before subscribing the room's loot
	# to the shared tray; otherwise it could interpret that same die as treasure.
	_resume_monster_treasures.call_deferred()


func _set_trap_retry(reason: String) -> void:
	if is_instance_valid(luck) and luck.context == "trap":
		luck.cancel()
	Log.info(Log.paint(reason + " Puedes repetir la tirada de trampa.", Log.GOLD))
	_trap_rolling = false
	environment_message = reason + " Pulsa una dirección para repetir la tirada de trampa."
	combat.summary = environment_message
	combat.changed.emit()


func _on_trap_failed(reason: String) -> void:
	if trap_roll_pending and _trap_rolling:
		_set_trap_retry("Tirada interrumpida: " + reason)


func _on_trap_cancelled() -> void:
	if trap_roll_pending and _trap_rolling:
		_set_trap_retry("Tirada cancelada.")


func cancel_trap_roll(discard: bool = false) -> void:
	if is_instance_valid(luck) and luck.context == "trap":
		luck.cancel()
	_rockfall_generation += 1
	_trap_rolling = false
	if discard:
		trap_roll_pending = false
		_trap_cell = null
		_rockfall_damage = false
		_rockfall_returning = false
		_rockfall_landing = null
	if is_instance_valid(_trap_tray) and _trap_tray.is_inside_tree():
		_trap_tray.cancel_roll()
	if trap_roll_pending:
		_set_trap_retry("Tirada interrumpida.")
		

#endregion


func _exit_tree() -> void:
	chest_roll_pending = false
	_chest_cell = null
	cancel_trap_roll(true)


#region construction

func approach_construction(target: Cell, new_direction: Vector2i) -> void:
	construction_direction = new_direction
	_approaching_encounter = false
	_destination = grid_position + new_direction
	_destination_position = current_cell.global_position.lerp(target.global_position, 0.5)
	is_moving = true
	construction_state_changed.emit()


func cancel_construction_approach() -> void:
	is_drawing_room = false
	_destination = grid_position
	_destination_position = current_cell.global_position
	is_moving = not global_position.is_equal_approx(_destination_position)


func start_construction(target: Cell, new_direction: Vector2i) -> void:
	construction_direction = new_direction
	is_building = true
	_approaching_encounter = false
	_destination = grid_position + new_direction
	_destination_position = current_cell.global_position.lerp(target.global_position, 0.5)
	is_moving = not global_position.is_equal_approx(_destination_position)
	construction_state_changed.emit()


func finish_ranged_construction() -> void:
	# Keep the preview midpoint while the shot resolves; do not enter combat yet.
	is_building = false
	_approaching_encounter = false
	_destination = grid_position
	_destination_position = global_position
	is_moving = false
	construction_state_changed.emit()


func finish_construction(target: Cell, advance: bool) -> void:
	is_building = false
	_approaching_encounter = false
	_destination = grid_position + construction_direction if advance else grid_position
	if advance and _get_encounter(target) != null:
		_encounter_cell = target
		combat_direction = construction_direction
		is_moving = false
		combat.begin(_get_encounter(target), target.get_encounter_health())
		
	else:
		_destination_position = target.global_position if advance else current_cell.global_position
		is_moving = true
		
	construction_state_changed.emit()


#endregion


func _try_begin_encounter() -> void:
	if monster_travel_pending or not is_instance_valid(_encounter_cell) or _encounter_cell.is_monster_walking:
		return
	if _encounter_cell.monster_entry_pending and monster_environment_resume.is_valid():
		monster_environment_resume.call(_encounter_cell)
		return
	_approaching_encounter = false
	var initial_health: int = _encounter_initial_health if _encounter_initial_health >= 0 else _encounter_cell.get_encounter_health()
	var auto_round: bool = _auto_first_round
	_encounter_initial_health = -1
	_auto_first_round = false
	combat.begin(_get_encounter(_encounter_cell), initial_health, auto_round)
	if auto_round and combat.active:
		combat.fight_round()


func start_ranged_encounter(target: Cell, new_direction: Vector2i, initial_health: int) -> void:
	_encounter_cell = target
	combat_direction = new_direction
	_destination = target.grid_position
	_destination_position = current_cell.global_position.lerp(target.global_position, 0.5)
	_approaching_encounter = true
	_encounter_initial_health = initial_health
	_auto_first_round = true
	is_moving = true
	construction_state_changed.emit()


func abort_ranged_approach() -> void:
	monster_travel_pending = false
	_approaching_encounter = false
	_auto_first_round = false
	_encounter_initial_health = -1
	_encounter_cell = null
	_destination = grid_position
	_destination_position = current_cell.global_position
	is_moving = not global_position.is_equal_approx(_destination_position)
	construction_state_changed.emit()


func _store_encounter_health() -> void:
	if monster_travel_pending or _approaching_encounter or not is_instance_valid(_encounter_cell) or combat.enemy == null:
		return
	var encounter: MonsterCatalog.MonsterDefinition = _encounter_cell.get_encounter()
	if encounter != null and encounter.name == combat.enemy.name:
		_encounter_cell.monster_health = combat.enemy_health


func _get_encounter(cell: Cell) -> MonsterCatalog.MonsterDefinition:
	return cell.get_encounter()


func _on_combat_finished(result: String) -> void:
	cancel_escape()
	if result == "victory":
		if not resolve_monster_defeat(_encounter_cell, combat.shield_active_on_victory, combat.sword_active_on_victory):
			return
		_destination_position = _encounter_cell.global_position
		is_moving = true
	elif result == "vanished" and is_instance_valid(_encounter_cell):
		_destination = _encounter_cell.grid_position
		_destination_position = _encounter_cell.global_position
		_encounter_cell = null
		combat_direction = Vector2i.ZERO
		is_moving = true
	elif result == "escape":
		_destination = grid_position
		_destination_position = current_cell.global_position
		is_moving = true
	else:
		is_moving = false


func resolve_monster_defeat(cell: Cell, allow_shield_healing: bool = true, allow_sword_healing: bool = true) -> bool:
	# The live encounter is the one-shot token, including an unmoved exit dragon.
	# Clear it before any signals so duplicate callbacks cannot grant rewards twice.
	if not is_instance_valid(cell):
		return false
	var defeated: MonsterCatalog.MonsterDefinition = cell.get_encounter()
	if defeated == null:
		return false
	var had_monster: bool = cell.monster != null
	var shield_heals: bool = allow_shield_healing and ObjectCatalog.Objects.MAGIC_SHIELD in inventory and ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.equipment.values()
	var sword_heals: bool = allow_sword_healing and ObjectCatalog.Objects.MAGIC_SWORD in inventory and ObjectCatalog.Objects.MAGIC_SWORD in Game.character.equipment.values()
	cell.treasures_remaining = clampi(defeated.treassure, 0, 2)
	cell.clear_encounter()
	if ObjectCatalog.Objects.VAMPIRE_FANGS in inventory and combat.health > 0 and combat.health < int(Game.character.max_health):
		combat.health += 1
		Log.info("%s: recuperas %s de salud (%s/%d)." % [Log.paint("Colmillos de vampiro", Log.GOLD), Log.paint("1", Log.GREEN), Log.paint(str(combat.health), Log.GREEN), int(Game.character.max_health)])
		Game.events.stats_changed.emit()
	if shield_heals and combat.health > 0 and combat.health < int(Game.character.max_health):
		combat.health += 1
		Log.info("%s: recuperas %s de salud (%s/%d)." % [Log.paint("Escudo mágico", Log.GOLD), Log.paint("1", Log.GREEN), Log.paint(str(combat.health), Log.GREEN), int(Game.character.max_health)])
		Game.events.stats_changed.emit()
	if sword_heals and combat.health > 0 and combat.health < int(Game.character.max_health):
		combat.health += 1
		Log.info("%s: recuperas %s de salud (%s/%d)." % [Log.paint("Espada mágica", Log.GOLD), Log.paint("1", Log.GREEN), Log.paint(str(combat.health), Log.GREEN), int(Game.character.max_health)])
		Game.events.stats_changed.emit()
	if had_monster:
		encounter_defeated.emit(cell)
	return true


func _valid_sandals_landing(cell: Cell) -> bool:
	return is_instance_valid(cell) and cell.is_revealed and not cell.is_rockfall and cell.room.type != RoomCatalog.RoomType.BLOCK and cell.get_encounter() == null


func _try_magic_sandals() -> bool:
	if combat.health > 0 or int(Game.character.equipment.get("shoes", -1)) != ObjectCatalog.Objects.MAGIC_SANDALS or ObjectCatalog.Objects.MAGIC_SANDALS not in inventory:
		return false
	var landing: Cell = _start_cell if _valid_sandals_landing(_start_cell) else null
	if landing == null:
		for index: int in range(_visited_cells.size() - 1, -1, -1):
			if _valid_sandals_landing(_visited_cells[index]):
				landing = _visited_cells[index]
				break
	if landing == null:
		Log.info(Log.paint("Las sandalias no encuentran ninguna sala visitada válida a la que regresar.", Log.GOLD))
		return false
	# Save the surviving opponent before clearing the player's encounter reference.
	_store_encounter_health()
	_rescue_generation += 1
	combat.health = 1
	combat.active = false
	combat.round_pending = false
	combat.outcome = "rescued"
	cancel_trap_roll(true)
	cancel_chest_roll()
	if is_instance_valid(luck):
		luck.cancel()
	# Release controllers and hand snapshots before publishing the new position.
	sandals_activated.emit()
	_approaching_encounter = false
	_auto_first_round = false
	_encounter_initial_health = -1
	_encounter_cell = null
	monster_travel_pending = false
	ranged_roll_pending = false
	is_building = false
	is_drawing_room = false
	combat_direction = Vector2i.ZERO
	construction_direction = Vector2i.ZERO
	direction = Vector2i.ZERO
	grid_position = landing.grid_position
	current_cell = landing
	level.current_cell = landing
	_destination = grid_position
	_destination_position = landing.global_position
	global_position = _destination_position
	is_moving = false
	_visited_cells.append(landing)
	Game.remove_object(ObjectCatalog.Objects.MAGIC_SANDALS)
	environment_message = "Las sandalias mágicas te devuelven a %s con 1 de salud." % str(grid_position)
	combat.summary = environment_message
	combat.roll_summary = ""
	Log.info(Log.paint(environment_message + " Se consumen.", Log.GOLD))
	Game.events.stats_changed.emit()
	cell_changed.emit(landing)
	construction_state_changed.emit()
	return true


func _collect_ring() -> bool:
	if not current_cell.has_ring:
		return false
	current_cell.has_ring = false
	if Game.has_object(ObjectCatalog.Objects.RING):
		return false
	Game.character["has_ring"] = true
	Log.info(Log.paint("¡Has encontrado el anillo! Ya puedes acceder a la salida.", Log.GOLD))
	Game.events.inventory_changed.emit()
	ring_collected.emit(current_cell)
	return true

	
func _is_valid_move(cell: Cell, new_direction: Vector2i) -> bool:
	var opened_ways: Array = cell.get_openned_ways()
	var quarter_rotation: int = Utils.dir_to_int(new_direction)
	return opened_ways[quarter_rotation]


func move_to_adjacent(new_direction: Vector2i) -> bool:
	if get_tree().paused:
		return false
	if ring_roll_pending:
		if is_instance_valid(magic_ring):
			magic_ring.retry()
		return false
	if monster_travel_pending:
		if monster_environment_retry.is_valid():
			monster_environment_retry.call()
		return false
	if is_drawing_room and not is_moving and not is_dead and not is_completed and not get_tree().paused:
		construction_retry_requested.emit(new_direction)
		return false
	if escape_confirmation_pending or is_moving or _approaching_encounter or is_completed or is_dead or is_drawing_room or chest_roll_pending or ranged_roll_pending or (combat != null and (combat.round_pending or combat.healing_roll_pending or combat.cloak_roll_pending)):
		return false
		
	if absi(new_direction.x) + absi(new_direction.y) != 1:
		return false
	if trap_roll_pending:
		if not _trap_rolling:
			_request_trap_roll()
		return false
		
	if is_building:
		construction_direction_requested.emit(new_direction)
		return false
		
	if combat.active:
		if new_direction == combat_direction:
			combat.fight_round()
		elif new_direction == -combat_direction:
			request_escape()
		return false
		
	direction = new_direction
	var destination: Vector2i = grid_position + new_direction
	var cell: Cell = level.cells.get(grid_position)
	var destination_cell: Cell = level.cells.get(destination)
	if not destination_cell:
		return false
	
	if not _is_valid_move(cell, direction):
		return false
	
	if not _is_valid_move(destination_cell, -direction):
		return false
		
	if not destination_cell.is_revealed:
		construction_requested.emit(new_direction)
		return is_building and is_moving
		
	if destination_cell.is_exit and not Game.character.has_ring:
		Log.reject(Log.paint("Salida bloqueada: necesitas el anillo.", Log.GOLD))
		exit_locked.emit(destination_cell)
		return false
		
	_destination = destination
	_destination_position = destination_cell.global_position
	if _get_encounter(destination_cell) != null:
		_encounter_cell = destination_cell
		combat_direction = new_direction
		_approaching_encounter = true
		_destination_position = current_cell.global_position.lerp(destination_cell.global_position, 0.5)
		
	is_moving = true
	construction_state_changed.emit()
	return true


func apply_control_action(action: StringName) -> void:
	if is_completed or is_dead or get_tree().paused:
		return
	var frame: int = Engine.get_process_frames()
	if int(_control_action_frames.get(action, -1)) == frame:
		return
	_control_action_frames[action] = frame
	if action in [&"build_rotate_right", &"build_rotate_left"]:
		if is_building and not is_moving:
			construction_rotation_requested.emit(1 if action == &"build_rotate_right" else -1)
		return
	direction = Vector2i.ZERO
	match action:
		&"move_north": direction = Vector2i.UP
		&"move_south": direction = Vector2i.DOWN
		&"move_west": direction = Vector2i.LEFT
		&"move_east": direction = Vector2i.RIGHT
	if direction != Vector2i.ZERO:
		move_to_adjacent(direction)


func _unhandled_input(event: InputEvent) -> void:
	if is_completed or is_dead or event.is_echo():
		return
	for action: StringName in [&"move_north", &"move_south", &"move_west", &"move_east", &"build_rotate_right", &"build_rotate_left"]:
		if event.is_action_pressed(action):
			if action in [&"build_rotate_right", &"build_rotate_left"] and not is_building:
				return
			apply_control_action(action)
			get_viewport().set_input_as_handled()
			return
