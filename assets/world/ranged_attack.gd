class_name RangedAttack
extends Node

signal enemy_damaged(cell: Cell, amount: int)

# Internal attack descriptor only: never an inventory item or catalog reward.
const SORCERESS_BOLT = ObjectCatalog.Objects.SORCERESS_BOLT
const MINOTAUR_CHARGE = ObjectCatalog.Objects.MINOTAUR_CHARGE
var _resolving_result: bool = false

@export var monster_walk_speed: float = 5.0

var player: Player
var level: Level
var selection: CellSelection
var construction: DungeonConstruction
var _preview_shot: bool = false
var _tray: DiceTray
var _pending: bool = false
var _encounter_shot: bool = false
var _shot_generation: int = -1
var _shot_enemy_health: int = -1
var _shot_damage_bonus: int = 0
var _shot_position: Vector3
var _resolving_opening: bool = false
var _opening_round_generation: int = -1
var _target: Cell
var _origin: Cell
var _definition: ObjectCatalog.ObjectDefinition
var _enemy: MonsterCatalog.MonsterDefinition
var _hands_before: Dictionary = {}
var _has_hand_snapshot: bool = false
var _waiting_first_round: bool = false
var traversal: MonsterTraversal
var _dead_loot_cell: Cell


func initialize(new_player: Player, new_level: Level, new_selection: CellSelection) -> void:
	player = new_player
	level = new_level
	selection = new_selection
	player.combat.changed.connect(_on_combat_changed)
	player.combat.finished.connect(_on_combat_finished)
	traversal = MonsterTraversal.new()
	traversal.name = "MonsterTraversal"
	add_child(traversal)
	traversal.initialize(self)


func bind_dice(tray: DiceTray) -> void:
	if _tray != null:
		return
	_tray = tray
	_tray.result_ready.connect(_on_result)
	_tray.roll_failed.connect(_on_failed)
	_tray.roll_cancelled.connect(_on_cancelled)


func _attack_definition(index: int) -> ObjectCatalog.ObjectDefinition:
	if index == MINOTAUR_CHARGE:
		return ObjectCatalog.ObjectDefinition.new(MINOTAUR_CHARGE, "Embestida del Minotauro", ObjectCatalog.EquipationType.NONE, "1d6 de daño, sin bonos ni críticos.", false, 1, 1, false, 0, 0)
	if index == SORCERESS_BOLT:
		return ObjectCatalog.ObjectDefinition.new(SORCERESS_BOLT, "Descarga de la Hechicera", ObjectCatalog.EquipationType.NONE, "1d6 de daño, sin bonos ni críticos.", false, 3, 1, true, 0, 0)
	return ObjectCatalog.get_object_by_index(index)


func _attack_available(index: int) -> bool:
	if index == MINOTAUR_CHARGE:
		return int(Game.character.get("archetype", -1)) == 10
	if index == SORCERESS_BOLT:
		return int(Game.character.get("archetype", -1)) == 6 and int(Game.character.get("sorceress_bolts_left", 3)) > 0
	return index in player.inventory


func try_sorceress_bolt() -> bool:
	return try_use(SORCERESS_BOLT)


func try_minotaur_charge() -> bool:
	return try_use(MINOTAUR_CHARGE)


func _is_sorceress_shot() -> bool:
	return _definition != null and int(_definition.object) == SORCERESS_BOLT


func _is_minotaur_charge() -> bool:
	return _definition != null and int(_definition.object) == MINOTAUR_CHARGE


func _is_ability_shot() -> bool:
	return _is_sorceress_shot() or _is_minotaur_charge()


func _commit_shot() -> void:
	# Commit before publishing damage/reward callbacks; duplicate results are ignored.
	_resolving_result = true
	if _is_sorceress_shot():
		Game.character["sorceress_bolts_left"] = int(Game.character.get("sorceress_bolts_left", 3)) - 1



func _log_ability_usage(index: int) -> void:
	if index == MINOTAUR_CHARGE:
		Log.info(Log.paint("Embestida resuelta. No puedes encadenar otro ataque inicial en este encuentro.", Log.GOLD))
	else:
		Log.info(Log.paint("Descarga resuelta: quedan %d de 3 en esta mazmorra." % int(Game.character.get("sorceress_bolts_left", 3)), Log.GOLD))


func range_rejection_reason(definition: ObjectCatalog.ObjectDefinition, target: Cell) -> String:
	if definition == null:
		return "El objeto no está disponible en el catálogo."
	if not is_instance_valid(target):
		return "Selecciona una casilla objetivo antes de disparar."
	if not target.is_revealed:
		return "La casilla seleccionada está sin descubrir."
	var delta: Vector2i = target.grid_position - player.grid_position
	var distance: int = absi(delta.x) + absi(delta.y)
	if distance < 1:
		return "El objetivo debe estar en otra casilla."
	if delta.x != 0 and delta.y != 0:
		return "El objetivo está en diagonal; solo puedes disparar en horizontal o vertical."
	if distance > definition.use_range:
		return "Fuera de alcance: el objetivo está a %d casillas y el alcance del objeto es %d." % [distance, definition.use_range]
	var direction: Vector2i = Vector2i(signi(delta.x), signi(delta.y))
	var previous: Cell = player.current_cell
	for step: int in range(1, distance + 1):
		var next: Cell = level.cells.get(player.grid_position + direction * step) as Cell
		if next == null:
			return "El objetivo está fuera de la mazmorra."
		if not next.is_revealed:
			return "El camino pasa por una casilla sin descubrir."
		if not previous.get_openned_ways()[Utils.dir_to_int(direction)] or not next.get_openned_ways()[Utils.dir_to_int(-direction)]:
			return "Hay una pared entre tu sala y el objetivo."
		if step < distance and next.has_ring and definition.object != ObjectCatalog.Objects.MAGIC_VINE and target.get_encounter() != null:
			return "El anillo sin recoger está en el recorrido del monstruo."
		if definition.object != ObjectCatalog.Objects.MAGIC_VINE and step < distance and next.get_encounter() != null:
			return "Otra criatura ocupa una casilla del recorrido del monstruo."
		previous = next
	var landing: Cell = level.cells[player.grid_position + direction]
	if definition.object != ObjectCatalog.Objects.MAGIC_VINE and landing != target and landing.get_encounter() != null:
		return "Otra criatura ocupa la casilla a la que se acercaría el monstruo."
	return ""


func target_in_range(definition: ObjectCatalog.ObjectDefinition, target: Cell) -> bool:
	return range_rejection_reason(definition, target).is_empty()


func _is_bomb_trap_target(target: Cell) -> bool:
	return is_instance_valid(target) and target.is_revealed and target.get_encounter() == null and not target.is_rockfall and target.room.type != RoomCatalog.RoomType.BLOCK and target.room_content >= RoomCatalog.RoomContent.SPRING_TRAP and target.room_content <= RoomCatalog.RoomContent.FIRE_TRAP


func rejection_reason(index: int, target: Cell) -> String:
	# Pure queries: HUD refreshes and can_use() must never append log messages.
	if not is_instance_valid(player) or not player.is_inside_tree():
		return "No hay un personaje activo."
	if _pending or _resolving_result or player.ranged_roll_pending:
		return "Ya hay un ataque a distancia en curso."
	if index == MINOTAUR_CHARGE:
		if int(Game.character.get("archetype", -1)) != 10:
			return "Esta habilidad pertenece al Minotauro · Guardia."
	if index == SORCERESS_BOLT:
		if int(Game.character.get("archetype", -1)) != 6:
			return "Esta habilidad pertenece a la Elfa · Hechicera."
		if int(Game.character.get("sorceress_bolts_left", 3)) <= 0:
			return "Ya has gastado las tres descargas de esta mazmorra."
	var spell_reason: String = Game.spell_rejection_reason(index)
	if not spell_reason.is_empty():
		return spell_reason
	if player.is_dead:
		return "El personaje está muerto."
	if player.is_completed:
		return "La mazmorra ya ha terminado."
	if player.get_tree().paused:
		return "No puedes disparar con el juego en pausa."
	if player.combat.active:
		return "No puedes usar un ataque a distancia durante el combate. Retrocede o dispara antes de fijar la sala."
	if player.is_building:
		return _preview_rejection_reason(index)
	if player.combat.round_pending:
		return "No puedes disparar durante un combate con una tirada pendiente."
	if player.is_moving or player._approaching_encounter:
		return "Debes estar parado en el centro de tu sala para disparar."
	if player.is_building or player.is_drawing_room:
		return "No puedes disparar mientras construyes una sala."
	if player.trap_roll_pending or player.chest_roll_pending:
		return "Espera a que termine la tirada pendiente."
	if not is_instance_valid(_tray) or not _tray.is_node_ready():
		return "El sistema de dados no está preparado."
	if _tray.busy or not selection.can_select():
		return "Debes estar en el centro de tu sala, sin tiradas pendientes."
	if not _attack_available(index):
		return "El objeto no está en tu inventario."
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	if definition == null or definition.use_range <= 0:
		return "Este objeto no es de uso a distancia."
	if definition.use_dice < 1 or definition.use_dice > DiceTray.MAX_DICE:
		return "El número de dados del objeto no es válido."
	if not is_instance_valid(target):
		return "Selecciona una casilla objetivo antes de disparar."
	if not target.is_revealed:
		return "La casilla seleccionada está sin descubrir."
	if index == ObjectCatalog.Objects.MAGIC_VINE:
		if target.room_content != RoomCatalog.RoomContent.EMPTY or target.get_encounter() != null or target.is_rockfall or target.room.type == RoomCatalog.RoomType.BLOCK:
			return "La enredadera requiere una casilla despejada: contenido EMPTY y sin monstruo."
	elif target.get_encounter() == null:
		if index != ObjectCatalog.Objects.BOMB:
			return "No hay ningún monstruo en la casilla seleccionada."
		if not _is_bomb_trap_target(target):
			return "La bomba necesita un monstruo o una trampa de cepo, lanzas, cuchillas o fuego."
	var range_reason: String = range_rejection_reason(definition, target)
	if not range_reason.is_empty():
		return range_reason
	if index == ObjectCatalog.Objects.DRAGON_SPEAR and not target.is_exit and not is_instance_valid(target.dragon_origin):
		return "La lanza dragón solo puede usarse contra el dragón."
	return ""


func can_activate_from_preview(index: int) -> bool:
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	return is_instance_valid(player) and player.is_inside_tree() and player.is_building and is_instance_valid(construction) and is_instance_valid(construction.preview) and is_instance_valid(construction.target) and not player.is_moving and not player.is_dead and not player.is_completed and not get_tree().paused and definition != null and definition.use_range > 0


func _preview_rejection_reason(index: int) -> String:
	if not is_instance_valid(construction) or not is_instance_valid(construction.preview) or not is_instance_valid(construction.target):
		return "No hay una sala en preview preparada."
	if player.is_moving or player.is_drawing_room or player._approaching_encounter or construction.preview.is_rotating or construction.selection_phase != DungeonConstruction.SelectionPhase.IDLE:
		return "Espera a que termine el movimiento, la selección o la rotación del preview."
	if player.monster_travel_pending or player.ring_roll_pending or player.escape_confirmation_pending or player.trap_roll_pending or player.chest_roll_pending or player.combat.round_pending or player.combat.healing_roll_pending or player.combat.cloak_roll_pending:
		return "Espera a que termine la acción pendiente."
	for tray: DiceTray in player.equipment_dice_trays:
		if is_instance_valid(tray) and tray.busy:
			return "Espera a que terminen los dados."
	if not is_instance_valid(_tray) or not _tray.is_node_ready() or _tray.busy:
		return "El sistema de dados no está preparado."
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	if not _attack_available(index) or definition == null or definition.use_range < 1 or definition.use_dice < 1 or definition.use_dice > DiceTray.MAX_DICE:
		return "No tienes un ataque a distancia disponible."
	if index == ObjectCatalog.Objects.MAGIC_VINE or construction.preview.get_encounter() == null:
		return "El preview debe contener un monstruo al que atacar."
	if construction.target.is_revealed or level.cells.get(construction.target.grid_position) != construction.target:
		return "La sala del preview ya no está disponible."
	var delta: Vector2i = construction.target.grid_position - player.grid_position
	if delta != construction.direction or absi(delta.x) + absi(delta.y) != 1:
		return "El preview debe estar junto a tu sala."
	var midpoint: Vector3 = player.current_cell.global_position.lerp(construction.target.global_position, 0.5)
	if not player.global_position.is_equal_approx(midpoint):
		return "Debes haber llegado al punto de preview."
	if not player.current_cell.get_openned_ways()[Utils.dir_to_int(delta)] or not construction.preview.get_openned_ways()[Utils.dir_to_int(-delta)]:
		return "Hay una pared entre tu sala y el monstruo del preview."
	if index == ObjectCatalog.Objects.DRAGON_SPEAR and not construction.target.is_exit and not is_instance_valid(construction.target.dragon_origin):
		return "La lanza dragón solo puede usarse contra el dragón."
	return ""


func _opening_rejection_reason(index: int, target: Cell) -> String:
	var encounter: CombatEncounter = player.combat
	if encounter.round_pending or encounter.healing_roll_pending or encounter.cloak_roll_pending or encounter.opening_shot_pending:
		return "No puedes disparar durante un combate con una tirada pendiente."
	if encounter.round_number != 0 or encounter.opening_shot_used:
		return "No puedes disparar durante un combate después del ataque inicial o del primer asalto."
	if not player.can_change_equipment() or player.monster_travel_pending:
		return "Debes estar parado y sin acciones pendientes para el disparo inicial."
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	if not _attack_available(index) or definition == null or definition.use_range <= 0 or definition.use_dice < 1 or definition.use_dice > DiceTray.MAX_DICE or index == ObjectCatalog.Objects.MAGIC_VINE:
		return "Este objeto no puede usarse como ataque inicial a distancia."
	if not is_instance_valid(_tray) or _tray.busy:
		return "Los dados no están preparados."
	if not is_instance_valid(target) or target != player._encounter_cell or level.cells.get(target.grid_position) != target or target.get_encounter() != encounter.enemy or encounter.enemy_health <= 0 or target.is_monster_walking or target.monster_entry_pending:
		return "El objetivo debe ser el monstruo de este combate."
	var reason: String = range_rejection_reason(definition, target)
	if not reason.is_empty():
		return reason
	if index == ObjectCatalog.Objects.DRAGON_SPEAR and not player.is_fighting_dragon():
		return "La lanza dragón solo puede usarse contra el dragón."
	return ""


func _opening_result_valid() -> bool:
	if not _encounter_shot or not is_instance_valid(_target) or not player.is_inside_tree() or get_tree().paused:
		return false
	if player.is_dead or player.is_completed or player.is_moving or player._approaching_encounter:
		return false
	if player.current_cell != _origin or not player.global_position.is_equal_approx(_shot_position):
		return false
	var encounter: CombatEncounter = player.combat
	if not encounter.active or encounter.generation != _shot_generation or encounter.round_number != 0 or encounter.opening_shot_used or not encounter.opening_shot_pending:
		return false
	if encounter.enemy != _enemy or encounter.enemy_health != _shot_enemy_health:
		return false
	if _target != player._encounter_cell or level.cells.get(_target.grid_position) != _target or _target.get_encounter() != _enemy or _target.is_monster_walking or _target.monster_entry_pending:
		return false
	if _is_ability_shot() and _target.get_encounter_health() != _shot_enemy_health:
		return false
	return _attack_available(int(_definition.object)) and target_in_range(_definition, _target)


func can_use(index: int, target: Cell) -> bool:
	return rejection_reason(index, target).is_empty()


func _report_rejection(index: int, reason: String) -> void:
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	var object_name: String = definition.name if definition != null else "Objeto"
	Log.reject(Log.paint("No puedes usar %s: %s" % [object_name, reason], Log.GOLD))


func try_use(index: int) -> bool:
	var from_preview: bool = player.is_building
	var target: Cell = construction.target if from_preview and is_instance_valid(construction) else selection.selected_cell
	var reason: String = rejection_reason(index, target)
	if not reason.is_empty():
		_report_rejection(index, reason)
		return false
		
	var definition: ObjectCatalog.ObjectDefinition = _attack_definition(index)
	if index == ObjectCatalog.Objects.BOMB and _is_bomb_trap_target(target):
		var trap_name: String = RoomCatalog.environment_name(target.room_content)
		target.room_content = RoomCatalog.RoomContent.EMPTY
		target.index = RoomCatalog.RoomType.INTERSECTION
		target.quarter_rotation = 0
		Game.remove_object(index)
		Log.info("Usas %s en %s: destruyes %s y la casilla se convierte en un cruce (tipo 4). La bomba se consume." % [Log.paint(definition.name, Log.GOLD), Log.paint(str(target.grid_position), Log.GOLD), Log.paint(trap_name, Log.GOLD)])
		player.room_inventory_changed.emit(target)
		return true
	if index == ObjectCatalog.Objects.MAGIC_VINE:
		target.room_content = RoomCatalog.RoomContent.VINES
		if Game.remove_object(index):
			Game.events.action_sound_requested.emit(&"magic")
		Log.info("Plantas %s en %s: 1d6 de daño a quien entre." % [Log.paint(definition.name, Log.GOLD), Log.paint(str(target.grid_position), Log.GOLD)])
		player.room_inventory_changed.emit(target)
		return true
		
	var damage_bonus: int = Game.ranged_damage_bonus(index)
	var bonuses: Array[int] = []
	if damage_bonus != 0:
		bonuses.append(damage_bonus)
	var format: DiceTray.ResultFormat = DiceTray.ResultFormat.SUM if index in [SORCERESS_BOLT, MINOTAUR_CHARGE] else DiceTray.ResultFormat.COMBAT
	if not _tray.configure_result(format, bonuses, PackedStringArray(["Arquero"])):
		_report_rejection(index, "No se pudo preparar la tirada del ataque a distancia.")
		return false
		
	_shot_damage_bonus = damage_bonus
	_target = target
	_origin = player.current_cell
	_definition = definition
	_enemy = target.get_encounter()
	_shot_enemy_health = target.get_encounter_health()
	_encounter_shot = player.combat.active
	if _encounter_shot:
		_shot_generation = player.combat.generation
		_shot_enemy_health = player.combat.enemy_health
		_shot_position = player.global_position
		player.combat.opening_shot_pending = true
	else:
		if not from_preview:
			selection.retain_for_action(target)
	_preview_shot = from_preview
	_shot_position = player.global_position
	_pending = true
	player.ranged_roll_pending = true
	if from_preview:
		# Lock before commit callbacks; commit the shown room/occupant exactly once.
		if construction.confirm_for_ranged() != target:
			cancel("No se pudo fijar la sala del preview.")
			return false
		if not _pending or not _preview_shot or not is_instance_valid(player) or not player.is_inside_tree():
			return false
		if player.get_tree().paused or player.is_dead or player.is_completed or target.get_encounter() == null:
			cancel("El ataque del preview ya no está disponible.")
			return false
		_enemy = target.get_encounter()
		_shot_enemy_health = target.get_encounter_health()
	_tray.values_label.tooltip_text = "%s: %dd6 + %d de Arquero, daño a distancia." % [definition.name, definition.use_dice, _shot_damage_bonus] if _shot_damage_bonus != 0 else "%s: %dd6 de daño a distancia, sin bonos." % [definition.name, definition.use_dice]
	# Casting is audible before the physical roll, never again at damage resolution.
	if definition.is_magic:
		Game.events.action_sound_requested.emit(&"magic")
	if not _tray.request_roll(definition.use_dice):
		cancel()
		_report_rejection(index, "No se pudo iniciar la tirada del ataque a distancia.")
		return false
	# Only accepted, started shots borrow equipment. An empty snapshot is valid.
	if definition.equipation_type != ObjectCatalog.EquipationType.NONE:
		_hands_before.clear()
		for slot: String in ["hand_1", "hand_2"]:
			if Game.character.equipment.has(slot):
				_hands_before[slot] = Game.character.equipment[slot]
		_has_hand_snapshot = true
		if index not in Game.character.equipment.values():
			Game.equip_object(index, true)
	player.combat.summary = "%s: tirando %dd6%s de daño a distancia…" % [definition.name, definition.use_dice, " + %d de Arquero" % _shot_damage_bonus if _shot_damage_bonus != 0 else ""]
	Log.info(Log.paint(player.combat.summary, Log.GOLD))
	player.combat.changed.emit()
	return true


func _on_result(values: Array[int]) -> void:
	if not _pending or _resolving_result:
		return
	if values.size() != _definition.use_dice:
		cancel("No se pudieron leer los dados del ataque a distancia. Puedes volver a usar el objeto.")
		return
	var damage: int = 0
	for value: int in values:
		if value < 1 or value > 6:
			cancel("Cara inválida en el ataque a distancia. Puedes volver a usar el objeto.")
			return
		damage += value
	damage += _shot_damage_bonus
	var damage_expression: String = Log.dice(values)
	if _shot_damage_bonus != 0:
		damage_expression += " + " + Log.paint(str(_shot_damage_bonus), Log.GOLD)
	if _encounter_shot:
		_resolve_encounter_shot(damage, values)
		return
	if not is_instance_valid(_target) or player.current_cell != _origin or player.is_moving or player.combat.active or player.is_dead or player.is_completed or get_tree().paused or not _attack_available(int(_definition.object)) or not target_in_range(_definition, _target):
		cancel("El objetivo del ataque a distancia ya no está disponible.")
		return
	var current_enemy: MonsterCatalog.MonsterDefinition = _target.get_encounter()
	if current_enemy == null or current_enemy.name != _enemy.name or ((_is_ability_shot() or _preview_shot) and (current_enemy != _enemy or _target.get_encounter_health() != _shot_enemy_health)):
		cancel("El monstruo seleccionado ya no está disponible.")
		return
	if _preview_shot and not player.global_position.is_equal_approx(_shot_position):
		cancel("Has abandonado el punto desde el que lanzaste el ataque del preview.")
		return
	var from_preview: bool = _preview_shot
	var target: Cell = _target
	var definition: ObjectCatalog.ObjectDefinition = _definition
	var enemy: MonsterCatalog.MonsterDefinition = _enemy
	var delta: Vector2i = target.grid_position - player.grid_position
	var direction: Vector2i = Vector2i(signi(delta.x), signi(delta.y))
	var landing: Cell = level.cells[player.grid_position + direction]
	var health_before_hit: int = target.get_encounter_health()
	var initial_health: int = maxi(0, health_before_hit - damage)
	var ability_shot: bool = _is_ability_shot()
	_commit_shot()
	enemy_damaged.emit(target, health_before_hit - initial_health)
	_release()
	# Keep resolution atomic through log/reward observers until the encounter exists.
	_resolving_result = true
	if ability_shot:
		_log_ability_usage(int(definition.object))
	if definition.consumable:
		Game.remove_object(int(definition.object))
	Log.info("%s · %s = %s de daño a %s. Salud inicial: %s/%d." % [Log.paint(definition.name, Log.GOLD), damage_expression, Log.paint(str(damage), Log.GREEN), Log.paint(enemy.name, Log.RED), Log.paint(str(initial_health), Log.RED), enemy.max_health])
	if initial_health == 0:
		if from_preview:
			player.abort_ranged_approach()
		_resolve_lethal_hit(target, enemy)
		_resolving_result = false
		return
	selection.clear()
	_waiting_first_round = _has_hand_snapshot
	player.ranged_equipment_locked = _waiting_first_round
	player.start_ranged_encounter(landing, direction, initial_health)
	traversal.begin(target, landing, initial_health)
	_resolving_result = false


func _resolve_encounter_shot(damage: int, values: Array[int]) -> void:
	if not _opening_result_valid():
		cancel("El disparo inicial ya no corresponde a este encuentro.")
		return
	var generation: int = _shot_generation
	var object_index: int = int(_definition.object)
	_waiting_first_round = _has_hand_snapshot
	player.ranged_equipment_locked = _waiting_first_round
	_resolving_opening = true
	var ability_shot: bool = _is_ability_shot()
	var ability_name: String = _definition.name if ability_shot else ""
	_commit_shot()
	var resolved: bool = player.combat.resolve_opening_shot(damage, object_index, values, _shot_damage_bonus, ability_name)
	if ability_shot:
		if resolved:
			_log_ability_usage(object_index)
		elif object_index == SORCERESS_BOLT:
			Game.character["sorceress_bolts_left"] = int(Game.character.get("sorceress_bolts_left", 0)) + 1
	_resolving_opening = false
	_release()
	if resolved and player.combat.active and player.combat.generation == generation:
		# Start on the next frame, after all shared result_ready listeners finish.
		_opening_round_generation = generation
	elif not resolved:
		_restore_hands()


func _resolve_lethal_hit(target: Cell, enemy: MonsterCatalog.MonsterDefinition, cause: String = "el ataque a distancia") -> void:
	var shield_was_equipped: bool = ObjectCatalog.Objects.MAGIC_SHIELD in player.inventory and ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.equipment.values()
	var sword_was_equipped: bool = ObjectCatalog.Objects.MAGIC_SWORD in player.inventory and ObjectCatalog.Objects.MAGIC_SWORD in Game.character.equipment.values()
	_restore_hands()
	# No melee encounter or approach: death and unopened loot stay at the hit cell.
	if not player.resolve_monster_defeat(target, shield_was_equipped, sword_was_equipped):
		return
	player.combat.summary = "¡%s derrotado por %s en la casilla %s!" % [enemy.name, cause, str(target.grid_position)]
	Log.info("%s derrotado por %s en la casilla %s." % [Log.paint(enemy.name, Log.GOLD), cause, Log.paint(str(target.grid_position), Log.GOLD)])
	if player.is_at_room_center():
		selection.select_cell(target.grid_position)
		selection.retain_for_action(target)
		player.open_ranged_treasures(target)
	else:
		_dead_loot_cell = target
	player.combat.changed.emit()


func _on_monster_path_death(cell: Cell, enemy: MonsterCatalog.MonsterDefinition) -> void:
	player.abort_ranged_approach()
	_resolve_lethal_hit(cell, enemy, "el entorno")


func _process(_delta: float) -> void:
	if _opening_round_generation >= 0 and not get_tree().paused:
		var generation: int = _opening_round_generation
		_opening_round_generation = -1
		if player.combat.active and player.combat.generation == generation and player.combat.opening_shot_used and player.combat.round_number == 0:
			player.combat.fight_round()
	if is_instance_valid(_dead_loot_cell) and player.is_at_room_center() and not player.get_tree().paused:
		var cell: Cell = _dead_loot_cell
		_dead_loot_cell = null
		selection.select_cell(cell.grid_position)
		selection.retain_for_action(cell)
		player.open_ranged_treasures(cell)


func _relocate(source: Cell, destination: Cell, enemy: MonsterCatalog.MonsterDefinition) -> void:
	if source == destination:
		return
	var dragon_exit: Cell = source if source.is_exit and not source.dragon_cleared else source.dragon_origin
	destination.monster = enemy
	destination.monster_health = source.get_encounter_health()
	source.monster_health = -1
	source.monster_entry_pending = false
	destination.monster_roll = source.monster_roll
	if destination.room_content == RoomCatalog.RoomContent.EMPTY:
		destination.room_content = RoomCatalog.RoomContent.MONSTER
	source.monster = null
	source.monster_roll = -1
	if source.room_content == RoomCatalog.RoomContent.MONSTER:
		source.room_content = RoomCatalog.RoomContent.EMPTY
	if is_instance_valid(dragon_exit):
		source.dragon_origin = null
		destination.dragon_origin = dragon_exit
		dragon_exit.dragon_location = destination
		dragon_exit._queue_floor_update()
	Log.info("%s se acerca a la casilla %s." % [Log.paint(enemy.name, Log.GOLD), Log.paint(str(destination.grid_position), Log.GOLD)])


func _restore_hands() -> void:
	if is_instance_valid(player):
		player.ranged_equipment_locked = false
	if not _has_hand_snapshot:
		return
	var hands: Dictionary = _hands_before.duplicate()
	_has_hand_snapshot = false
	_waiting_first_round = false
	_hands_before.clear()
	Game._restore_hand_equipment(hands)


func _on_combat_changed() -> void:
	if _pending and _encounter_shot and not _resolving_opening and not _opening_result_valid():
		cancel("El encuentro ha cambiado; el disparo inicial se cancela.")
		return
	# Resolution has already calculated damage with the shot's equipment.
	# A cancelled/failed first round has round_number == 0 and must not restore yet.
	if _waiting_first_round and player.combat.round_number >= 1:
		_restore_hands()


func _on_combat_finished(_outcome: String) -> void:
	_opening_round_generation = -1
	if _pending and _encounter_shot and not _resolving_opening:
		cancel()
	if _waiting_first_round:
		_restore_hands()


func _release() -> void:
	if _encounter_shot and is_instance_valid(player) and player.combat.generation == _shot_generation:
		player.combat.opening_shot_pending = false
	_encounter_shot = false
	_preview_shot = false
	_pending = false
	_resolving_result = false
	if is_instance_valid(player):
		player.ranged_roll_pending = false
	_target = null
	_origin = null
	_definition = null
	_enemy = null
	_shot_damage_bonus = 0


func cancel(message: String = "") -> void:
	_opening_round_generation = -1
	_dead_loot_cell = null
	if is_instance_valid(traversal):
		traversal.cancel()
	_restore_hands()
	if not _pending:
		return
	var return_to_center: bool = _preview_shot
	_release()
	if return_to_center and is_instance_valid(player) and player.is_inside_tree() and is_instance_valid(player.current_cell):
		player.abort_ranged_approach()
	if is_instance_valid(_tray) and _tray.is_inside_tree():
		_tray.cancel_roll()
	if not message.is_empty() and is_instance_valid(player) and player.is_inside_tree():
		player.combat.summary = message
		Log.info(Log.paint(message, Log.GOLD))
		player.combat.changed.emit()


func _on_failed(reason: String) -> void:
	if _pending:
		cancel("Ataque a distancia interrumpido: %s Puedes volver a usar el objeto." % reason)


func _on_cancelled() -> void:
	if _pending:
		cancel("Ataque a distancia cancelado. Puedes volver a usar el objeto.")


func _exit_tree() -> void:
	cancel()
