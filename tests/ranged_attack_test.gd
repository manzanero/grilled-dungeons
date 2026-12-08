class_name RangedAttackTest
extends Node

const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")
const ORIGIN = Vector2i(3, 6)
const NORTH = Vector2i.UP


func _fixture() -> DungeonUi:
	Game.create_character("Arquero", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	Game.character.base_bonus = 0
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	var player: Player = ui.world.player
	player.set_process(false)
	ui.world.ranged_attack.monster_walk_speed = 500.0
	for cell: Cell in player.level.cells.values():
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	player.grid_position = ORIGIN
	player.current_cell = player.level.cells[ORIGIN]
	player.level.current_cell = player.current_cell
	player.global_position = player.current_cell.global_position
	player._destination = ORIGIN
	player._destination_position = player.global_position
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.add_object(ObjectCatalog.Objects.BOW)
	Game.events.equipment_changed.emit()
	return ui


func _monster(ui: DungeonUi, coordinates: Vector2i) -> Cell:
	var cell: Cell = ui.world.level.cells[coordinates]
	cell.monster = MonsterCatalog.get_by_index(1)
	cell.room_content = RoomCatalog.RoomContent.MONSTER
	cell.monster_roll = 7
	cell.room_roll = 8
	ui.world.level.metadata.monsters[7].used = 1
	ui.world.level.metadata.monsters[7].killed = 0
	return cell


func _deliver(tray: DiceTray, values: Array[int]) -> void:
	tray._stop_pending()
	tray.roller.rolling = false
	tray.state = DiceTray.State.READY
	tray.last_values = values.duplicate()
	tray._refresh_result_text()
	tray.result_ready.emit(values)


func test_missing_selection_reports_reason_and_cannot_equip_without_valid_shot() -> void:
	var ui: DungeonUi = _fixture()
	var before: Array = Game.character.inventory.duplicate()
	var log_count: int = ui.logs_container.get_child_count()
	ui.player_hud._inventory_cards[0]._on_hold_started()
	ui.player_hud._inventory_cards[0]._on_activation_button_pressed()
	assert(not ui.player_hud._inventory_cards[0].activated)
	assert(not ui.world.player.ranged_roll_pending and not ui.player_dice_tray.busy)
	for index: int in ObjectCatalog.object_data:
		if ObjectCatalog.get_object_by_index(index).use_range > 0:
			assert(not Game.equip_object(index))
	assert(Game.character.equipment.is_empty() and Game.character.inventory == before)
	assert(ui.logs_container.get_child_count() == log_count + 1)
	var message: RichTextLabel = ui.logs_container.get_child(log_count) as RichTextLabel
	assert(message.get_parsed_text().contains("Selecciona una casilla"))
	assert(message.text.contains(Log.GOLD))
	await _dispose(ui)


func test_diagonal_distance_unknown_empty_and_walls_do_nothing() -> void:
	var ui: DungeonUi = _fixture()
	var ranged: RangedAttack = ui.world.ranged_attack
	var bow: int = ObjectCatalog.Objects.BOW
	var diagonal: Cell = _monster(ui, ORIGIN + Vector2i(1, -1))
	var far: Cell = _monster(ui, ORIGIN + NORTH * 4)
	var target: Cell = _monster(ui, ORIGIN + NORTH * 3)
	for invalid: Cell in [diagonal, far]:
		assert(ui.world.selection.select_cell(invalid.grid_position))
		assert(not ranged.try_use(bow))
	assert(ui.world.selection.select_cell(target.grid_position))
	ui.world.player.current_cell.index = 1
	ui.world.player.current_cell.quarter_rotation = 1
	assert(not ranged.try_use(bow)) # Closed source edge.
	ui.world.player.current_cell.index = 4
	var intermediate: Cell = ui.world.level.cells[ORIGIN + NORTH]
	intermediate.index = 2
	assert(not ranged.try_use(bow)) # Entry open, onward edge closed.
	intermediate.index = 4
	target.index = 1
	target.quarter_rotation = 1
	assert(not ranged.try_use(bow)) # Closed target edge.
	target.index = 4
	target.is_revealed = false
	assert(not ranged.try_use(bow))
	target.is_revealed = true
	intermediate.monster = MonsterCatalog.get_by_index(2)
	assert(not ranged.try_use(bow)) # Must not overwrite the nearer occupant.
	intermediate.monster = null
	var empty: Cell = ui.world.level.cells[ORIGIN + Vector2i.LEFT]
	assert(ui.world.selection.select_cell(empty.grid_position))
	assert(not ranged.try_use(bow))
	assert(not ui.world.player.ranged_roll_pending and not ui.player_dice_tray.busy)
	assert(Game.character.equipment.is_empty() and ObjectCatalog.Objects.BOW in Game.character.inventory)
	await _dispose(ui)


func test_bow_uses_one_damage_die_then_automatic_normal_first_round() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 3)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	var blue_requests: Array[int] = [0]
	var red_requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: blue_requests[0] += 1)
	ui.enemy_dice_tray.roll_started.connect(func() -> void: red_requests[0] += 1)
	assert(ui.world.selection.select_cell(target.grid_position))
	ui.player_hud._inventory_cards[0]._on_hold_started()
	ui.player_hud._inventory_cards[0]._on_activation_button_pressed()
	assert(ui.world.player.ranged_roll_pending and ui.player_dice_tray._count == 1)
	assert(not ui.world.player.move_to_adjacent(Vector2i.LEFT))
	assert(ui.world.selection.selected_cell == target)
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW and Game.character.equipment.hand_2 == ObjectCatalog.Objects.BOW)
	assert(ui.player_hud._inventory_cards[0].activated)
	_deliver(ui.player_dice_tray, [2])
	assert(target.monster == null and target.monster_roll == -1 and target.room_roll == 8)
	assert(ui.world.ranged_attack.traversal.current_cell.monster.name == "Golem")
	assert(ui.world.ranged_attack.traversal.current_cell.monster_roll == 7)
	assert(ui.world.level.metadata.monsters[7].used == 1)
	assert(ui.world.player.is_moving and not ui.world.player.ranged_roll_pending)
	await _finish_approach(ui)
	assert(ui.world.player.global_position.is_equal_approx(ui.world.player.current_cell.global_position.lerp(landing.global_position, 0.5)))
	assert(ui.world.player.combat.active and ui.world.player.combat.round_pending)
	assert(ui.world.player.combat.enemy_health == 10 and ui.world.player.combat.enemy.max_health == 12)
	assert(ui.player_dice_tray._count == 2 and blue_requests[0] == 2)
	_deliver(ui.player_dice_tray, [3, 3])
	_deliver(ui.enemy_dice_tray, [1, 1])
	assert(ui.world.player.combat.round_number == 1 and ui.world.player.combat.enemy_health == 2)
	assert(blue_requests[0] == 2 and red_requests[0] == 1)
	assert(ObjectCatalog.Objects.BOW in Game.character.inventory)
	assert(Game.character.equipment.is_empty())
	await _dispose(ui)


func test_ranged_approach_works_in_all_four_cardinal_directions() -> void:
	for direction: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _monster(ui, ORIGIN + direction * 2)
		var landing: Cell = ui.world.level.cells[ORIGIN + direction]
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		_deliver(ui.player_dice_tray, [1])
		await _finish_approach(ui)
		assert(ui.world.player.combat_direction == direction and ui.world.player._destination == landing.grid_position)
		assert(ui.world.player.global_position.is_equal_approx(ui.world.player.current_cell.global_position.lerp(landing.global_position, 0.5)))
		assert(ui.world.player.combat.active and ui.world.player.combat.round_pending and ui.world.player.combat.enemy_health == 11)
		await _dispose(ui)


func test_consumable_is_not_spent_on_failure_and_uses_use_dice_only_once() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var item: int = ObjectCatalog.Objects.FIRE_BALL
	Game.add_object(item)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(item))
	assert(ui.player_dice_tray._count == 3) # Range is 2, damage is 3 dice.
	ui.player_dice_tray.roll_failed.emit("Prueba de interrupción")
	assert(item in Game.character.inventory and not ui.world.player.ranged_roll_pending)
	assert(target.monster != null and not ui.world.player.is_moving)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(item))
	_deliver(ui.player_dice_tray, [1, 2, 3])
	assert(item not in Game.character.inventory)
	await _finish_approach(ui)
	assert(ui.world.player.combat.enemy_health == 6 and ui.player_dice_tray._count == 2)
	assert(ui.world.player.combat.round_pending)
	await _dispose(ui)


func test_lethal_shot_gives_one_victory_and_normal_room_loot_without_combat_round() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_deliver(ui.player_dice_tray, [6, 6, 6])
	ui.world.player._process(10.0)
	assert(not ui.world.player.combat.active and ui.world.player.combat.round_number == 0)
	assert(not ui.world.player.is_moving and ui.world.player.grid_position == ORIGIN)
	assert(ui.world.player.chest_roll_pending and target.treasures_remaining == 2)
	assert(ui.world.selection.selected_cell == target)
	assert(not ui.world.player.combat.round_pending and target.monster == null)
	assert(ui.world.level.metadata.monsters[7].killed == 1 and ui.world.level.metadata.monsters[7].used == 1)
	assert(not ui.world.player.move_to_adjacent(NORTH))
	await get_tree().create_timer(0.05).timeout
	assert(ui.player_dice_tray._count == 2)
	_deliver(ui.player_dice_tray, [6, 5])
	assert(ui.world.selection.selected_cell == target)
	assert(ui.room_hud._room_cards[0].visible and ui.room_hud._room_cards[0].activation_button.disabled)
	assert(not ui.world.player.pick_up_room_object(target.room_inventory[0]))
	_deliver(ui.player_dice_tray, [2, 4])
	assert(target.room_inventory.size() == 2 and target.treasures_remaining == 0)
	assert(not ui.world.player.chest_roll_pending)
	assert(ObjectCatalog.Objects.GREAT_STEEL_AXE not in Game.character.inventory)
	assert(ui.world.selection.selected_cell == target)
	assert(ui.world.player.grid_position == ORIGIN)
	assert(ui.world.player.move_to_adjacent(NORTH))
	ui.world.player._process(10.0)
	assert(ui.world.player.current_cell == target and not ui.world.player.chest_roll_pending)
	assert(ui.world.player.pick_up_room_object(target.room_inventory[0]))
	assert(ui.world.level.metadata.monsters[7].killed == 1)
	await _dispose(ui)


func test_cancel_and_late_or_malformed_results_do_not_consume_or_move_monster() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var item: int = ObjectCatalog.Objects.FIRE_BALL
	Game.add_object(item)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(item))
	ui.world.ranged_attack.cancel()
	_deliver(ui.player_dice_tray, [6, 6, 6])
	assert(target.monster != null and item in Game.character.inventory and not ui.world.player.is_moving)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(item))
	_deliver(ui.player_dice_tray, [2, 3])
	assert(not ui.world.player.ranged_roll_pending and item in Game.character.inventory)
	assert(target.monster != null and not ui.world.player.combat.active)
	await _dispose(ui)


func test_dragon_spear_rejects_other_monsters_and_moving_dragon_does_not_clear_exit_early() -> void:
	var ui: DungeonUi = _fixture()
	var ordinary: Cell = _monster(ui, ORIGIN + Vector2i.RIGHT * 2)
	var exit_cell: Cell = ui.world.level.cells[ORIGIN + NORTH * 2]
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	exit_cell.is_exit = true
	exit_cell.dragon_cleared = false
	Game.add_object(ObjectCatalog.Objects.DRAGON_SPEAR)
	assert(ui.world.selection.select_cell(ordinary.grid_position))
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(ui.world.selection.select_cell(exit_cell.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(ObjectCatalog.Objects.DRAGON_SPEAR in Game.character.equipment.values())
	_deliver(ui.player_dice_tray, [1, 1, 1])
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.equipment.values())
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	assert(not exit_cell.dragon_cleared and exit_cell.dragon_location == landing)
	assert(exit_cell.get_encounter() == null and landing.dragon_origin == exit_cell)
	assert(landing.get_encounter().name == MonsterCatalog.get_by_index(0).name)
	await _finish_approach(ui)
	assert(ui.world.player.combat.active and ui.world.player.combat.round_pending)
	ui.combat_dice_sequence.cancel()
	Game.character.base_bonus = 100
	ui.world.player.combat.resolve_round([6, 6], [1, 1, 1])
	assert(exit_cell.dragon_cleared and exit_cell.dragon_location == null)
	assert(landing.monster == null and not ui.world.player.is_completed)
	await _dispose(ui)


func _defeat_pulled_monster(ui: DungeonUi, target: Cell) -> void:
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [1]) # It survives and walks to the adjacent room.
	if RoomCatalog.requires_environment_roll(ui.world.player.level.cells[ORIGIN + NORTH].room_content):
		for attempt: int in range(30):
			if ui.world.ranged_attack.traversal._rolling:
				break
			await get_tree().create_timer(0.01).timeout
		assert(ui.world.ranged_attack.traversal._rolling)
		_deliver(ui.enemy_dice_tray, [6])
	await _finish_approach(ui)
	ui.combat_dice_sequence.cancel()
	Game.character.base_bonus = 100
	ui.world.player.combat.resolve_round([6, 6], [1, 1])
	ui.world.player._process(10.0) # Melee victory: arrive at the adjacent room.


func test_pulled_monster_preserves_trap_and_loot_starts_after_trap_result() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	landing.room_content = RoomCatalog.RoomContent.SPRING_TRAP
	await _defeat_pulled_monster(ui, target)
	assert(ui.world.player.current_cell == landing and ui.world.player.trap_roll_pending)
	assert(landing.room_content == RoomCatalog.RoomContent.SPRING_TRAP and landing.treasures_remaining == 2)
	_deliver(ui.player_dice_tray, [6])
	await get_tree().create_timer(0.05).timeout
	assert(not ui.world.player.trap_roll_pending and ui.world.player.chest_roll_pending)
	assert(ui.player_dice_tray._count == 2)
	_deliver(ui.player_dice_tray, [6, 5])
	_deliver(ui.player_dice_tray, [2, 4])
	assert(landing.room_inventory.size() == 2 and landing.treasures_remaining == 0)
	await _dispose(ui)


func test_full_landing_room_keeps_existing_items_and_resumes_loot_when_space_is_freed() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	landing.room_inventory = [ObjectCatalog.Objects.STING_SWORD, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.WOODEN_SHIELD, ObjectCatalog.Objects.HEALTH_POTION]
	var previous_items: Array[int] = landing.room_inventory.duplicate()
	await _defeat_pulled_monster(ui, target)
	assert(landing.room_inventory == previous_items and landing.treasures_remaining == 2)
	assert(not ui.world.player.chest_roll_pending)
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ui.world.player.chest_roll_pending)
	_deliver(ui.player_dice_tray, [6, 5])
	assert(landing.room_inventory.size() == 4 and landing.treasures_remaining == 1)
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.RUSTY_ARMOR))
	_deliver(ui.player_dice_tray, [6, 6])
	assert(landing.room_inventory.size() == 4 and landing.treasures_remaining == 0)
	assert(ObjectCatalog.Objects.WOODEN_SHIELD in landing.room_inventory and ObjectCatalog.Objects.HEALTH_POTION in landing.room_inventory)
	assert(ObjectCatalog.Objects.GREAT_STEEL_AXE in landing.room_inventory and ObjectCatalog.Objects.ICE_STAFF in landing.room_inventory)
	await _dispose(ui)


func _expect_rejection(ui: DungeonUi, target: Cell, fragment: String, index: int = ObjectCatalog.Objects.BOW) -> void:
	if target != null:
		assert(ui.world.selection.select_cell(target.grid_position))
	else:
		ui.world.selection.clear()
	var equipment_before: Dictionary = Game.character.equipment.duplicate()
	var inventory_before: Array = Game.character.inventory.duplicate()
	var position_before: Vector3 = ui.world.player.global_position
	var generation: int = ui.player_dice_tray._generation
	var before: int = ui.logs_container.get_child_count()
	assert(not ui.world.ranged_attack.can_use(index, target))
	assert(ui.logs_container.get_child_count() == before) # Queries stay silent.
	ui.player_hud._on_object_equipped(index, true)
	assert(ui.logs_container.get_child_count() == before + 1)
	var label: RichTextLabel = ui.logs_container.get_child(before) as RichTextLabel
	assert(label.get_parsed_text().contains(fragment))
	assert(label.text.contains(Log.GOLD))
	assert(Game.character.equipment == equipment_before and Game.character.inventory == inventory_before)
	assert(ui.world.player.global_position == position_before and ui.player_dice_tray._generation == generation)
	assert(not ui.world.player.ranged_roll_pending)


func test_rejection_log_explains_missing_monster_unknown_diagonal_range_walls_and_occupied_landing() -> void:
	var ui: DungeonUi = _fixture()
	_expect_rejection(ui, null, "Selecciona una casilla")
	_expect_rejection(ui, ui.world.level.cells[ORIGIN + Vector2i.LEFT], "No hay ningún monstruo")
	_expect_rejection(ui, _monster(ui, ORIGIN + Vector2i(1, -1)), "diagonal")
	_expect_rejection(ui, _monster(ui, ORIGIN + NORTH * 4), "Fuera de alcance")
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	target.is_revealed = false
	_expect_rejection(ui, target, "sin descubrir")
	target.is_revealed = true
	var middle: Cell = ui.world.level.cells[ORIGIN + NORTH]
	middle.index = 2
	_expect_rejection(ui, target, "pared")
	middle.index = 4
	middle.is_revealed = false
	_expect_rejection(ui, target, "camino pasa por una casilla sin descubrir")
	middle.is_revealed = true
	middle.monster = MonsterCatalog.get_by_index(2)
	_expect_rejection(ui, target, "Otra criatura")
	middle.monster = null
	Game.add_object(ObjectCatalog.Objects.DRAGON_SPEAR)
	_expect_rejection(ui, target, "solo puede usarse contra el dragón", ObjectCatalog.Objects.DRAGON_SPEAR)
	await _dispose(ui)


func test_only_accepted_shot_borrows_equipment_and_cancel_restores_before_retry() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	_expect_rejection(ui, _monster(ui, ORIGIN + Vector2i(1, -1)), "diagonal")
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.STING_SWORD)
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var equipment_events: Array[int] = [0]
	Game.events.equipment_changed.connect(func() -> void: equipment_events[0] += 1)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW and Game.character.equipment.hand_2 == ObjectCatalog.Objects.BOW)
	assert(ObjectCatalog.Objects.STING_SWORD in Game.character.inventory and equipment_events[0] == 1)
	ui.world.ranged_attack.cancel()
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.STING_SWORD)
	assert(equipment_events[0] == 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(equipment_events[0] == 3)
	await _dispose(ui)


func test_none_type_shot_preserves_equipment_and_consumable_is_spent_on_resolution() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STEEL_ARMOR)
	assert(Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	var equipment_before: Dictionary = Game.character.equipment.duplicate()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(Game.character.equipment == equipment_before and ObjectCatalog.Objects.FIRE_BALL in Game.character.inventory)
	_deliver(ui.player_dice_tray, [1, 2, 3])
	assert(Game.character.equipment == equipment_before and ObjectCatalog.Objects.FIRE_BALL not in Game.character.inventory)
	for label: RichTextLabel in ui.logs_container.get_children():
		assert(not label.get_parsed_text().contains("Equipas Bola de fuego"))
	await _dispose(ui)


func test_pending_shot_movement_and_combat_rejections_do_not_interrupt_the_active_roll() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	var generation: int = ui.player_dice_tray._generation
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	var last: RichTextLabel = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(last.get_parsed_text().contains("Ya hay un ataque a distancia en curso"))
	assert(ui.world.player.ranged_roll_pending and ui.player_dice_tray._generation == generation)
	_deliver(ui.player_dice_tray, [2])
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	last = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(last.get_parsed_text().contains("Debes estar parado"))
	await _finish_approach(ui)
	generation = ui.player_dice_tray._generation
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	last = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(last.get_parsed_text().contains("durante un combate"))
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray._generation == generation)
	await _dispose(ui)


func _finish_approach(ui: DungeonUi) -> void:
	ui.world.player._process(10.0)
	for attempt: int in range(60):
		if not ui.world.ranged_attack.traversal.busy and not ui.world.player._encounter_cell.is_monster_walking:
			break
		await get_tree().create_timer(0.05).timeout
	assert(not ui.world.player._encounter_cell.is_monster_walking)
	ui.world.player._process(0.0)


func test_uncollected_ring_blocks_each_intermediate_cell_before_dice_or_consumption() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 3)
	var attack: RangedAttack = ui.world.ranged_attack
	var spell: int = ObjectCatalog.Objects.BOMB
	assert(Game.add_object(spell) and ui.world.selection.select_cell(target.grid_position))
	for step: int in [1, 2]:
		var room: Cell = ui.world.level.cells[ORIGIN + NORTH * step]
		room.has_ring = true
		assert(attack.rejection_reason(spell, target).contains("anillo sin recoger"))
		assert(not attack.try_use(spell) and not ui.player_dice_tray.busy)
		assert(Game.has_object(spell) and target.get_encounter_health() == 12)
		room.has_ring = false
	assert(attack.try_use(spell) and ui.player_dice_tray.busy)
	ui.player_dice_tray.cancel_roll()
	await _dispose(ui)


func test_each_walk_sprite_is_first_shown_at_previous_cell_not_its_destination() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.ranged_attack.monster_walk_speed = 15.0
	var source: Cell = _monster(ui, ORIGIN + NORTH * 3)
	source._update()
	var middle: Cell = ui.world.level.cells[ORIGIN + NORTH * 2]
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	middle._update()
	landing._update()
	var positions: Array[Vector3] = []
	var prior_sprites_hidden: Array[bool] = []
	var expected: Array[Vector3] = [source.monster_placeholder.global_position, middle.monster_placeholder.global_position]
	for step: int in range(2):
		var previous: Sprite3D = source.monster_placeholder if step == 0 else middle.monster_placeholder
		var next: Sprite3D = middle.monster_placeholder if step == 0 else landing.monster_placeholder
		next.visibility_changed.connect(func() -> void:
			if next.visible:
				positions.append(next.global_position)
				prior_sprites_hidden.append(not previous.visible))
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [2])
	await _finish_approach(ui)
	assert(positions.size() == 2 and prior_sprites_hidden == [true, true])
	assert(positions[0].is_equal_approx(expected[0]) and positions[1].is_equal_approx(expected[1]))
	await _dispose(ui)


func test_survivor_moves_continuously_and_player_waits_at_midpoint() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.ranged_attack.monster_walk_speed = 20.0
	var source: Cell = _monster(ui, ORIGIN + NORTH * 3)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	var start_position: Vector3 = source.monster_placeholder.global_position
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [2])
	var walking: Cell = ui.world.ranged_attack.traversal.current_cell
	assert(walking.is_monster_walking)
	assert(walking.monster_placeholder.global_position.is_equal_approx(start_position))
	ui.world.player._process(10.0)
	assert(not ui.world.player.is_moving and ui.world.player._approaching_encounter)
	assert(not ui.world.player.combat.active and not ui.world.player.combat.round_pending)
	assert(not ui.world.player.move_to_adjacent(Vector2i.RIGHT))
	assert(not ui.world.selection.can_select() and not ui.world.player.can_interact_room_inventory())
	await get_tree().create_timer(0.12).timeout
	var partial_position: Vector3 = walking.monster_placeholder.global_position
	var end_position: Vector3 = landing.global_position + Vector3(0, 0.9, 0)
	assert(partial_position.distance_to(start_position) > 0.1)
	assert(partial_position.distance_to(end_position) > 0.1)
	assert(walking.is_monster_walking and not source.monster_placeholder.visible)
	walking._update() # A floor/HUD refresh must not snap the moving sprite.
	assert(walking.monster_placeholder.global_position.is_equal_approx(partial_position))
	assert(not ui.world.player.combat.active)
	await _finish_approach(ui)
	assert(landing.monster_placeholder.global_position.is_equal_approx(end_position))
	assert(ui.world.player.combat.active and ui.world.player.combat.round_pending)
	assert(ui.world.player.combat.enemy_health == 10)
	var generation: int = ui.player_dice_tray._generation
	ui.world.player._process(0.0)
	assert(ui.player_dice_tray._generation == generation)
	await _dispose(ui)


func test_monster_arriving_first_waits_for_player_and_pause_freezes_walk() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.ranged_attack.monster_walk_speed = 20.0
	var source: Cell = _monster(ui, ORIGIN + NORTH * 3)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [1])
	await get_tree().create_timer(0.1).timeout
	get_tree().paused = true
	var walking: Cell = ui.world.ranged_attack.traversal.current_cell
	var paused_position: Vector3 = walking.monster_placeholder.position
	await get_tree().create_timer(0.15).timeout
	assert(walking.monster_placeholder.position.is_equal_approx(paused_position))
	assert(walking.is_monster_walking and not ui.world.player.combat.active)
	get_tree().paused = false
	await get_tree().create_timer(0.55).timeout
	assert(not landing.is_monster_walking)
	assert(ui.world.player.is_moving and not ui.world.player.combat.active)
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and ui.world.player.combat.enemy_health == 11)
	await _dispose(ui)


func test_lethal_distant_shot_and_adjacent_survivor_do_not_start_monster_walk() -> void:
	var ui: DungeonUi = _fixture()
	var source: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_deliver(ui.player_dice_tray, [6, 6, 6])
	assert(not landing.is_monster_walking and landing._monster_walk_tween == null)
	ui.world.player._process(10.0)
	assert(not ui.world.player.combat.active and not ui.world.player.combat.round_pending)
	assert(not ui.world.player.is_moving and not ui.world.player._approaching_encounter)
	assert(ui.world.player.grid_position == ORIGIN and ui.world.player.is_at_room_center())
	assert(source.treasures_remaining == 2 and source.get_encounter() == null)
	assert(landing.treasures_remaining == 0 and landing.monster == null)
	assert(ui.world.player.chest_roll_pending)
	_deliver(ui.player_dice_tray, [6, 6, 6]) # Ignore the impact until the deferred loot roll starts.
	assert(source.treasures_remaining == 2 and ui.world.level.metadata.monsters[7].killed == 1)
	await get_tree().create_timer(0.05).timeout
	_deliver(ui.player_dice_tray, [6, 5])
	_deliver(ui.player_dice_tray, [2, 4])
	assert(source.room_inventory.size() == 2 and source.treasures_remaining == 0)
	assert(ui.world.selection.selected_cell == source)
	assert(ui.world.player.move_to_adjacent(NORTH))
	ui.world.player._process(10.0)
	assert(not ui.world.player.chest_roll_pending)
	assert(ui.world.player.move_to_adjacent(NORTH))
	ui.world.player._process(10.0)
	assert(ui.world.player.current_cell == source and not ui.world.player.chest_roll_pending)
	await _dispose(ui)
	ui = _fixture()
	source = _monster(ui, ORIGIN + NORTH)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [1])
	assert(not source.is_monster_walking)
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and ui.world.player.combat.enemy_health == 11)
	await _dispose(ui)


func test_lethal_hit_preserves_original_and_intermediate_floor_contents_without_entering_them() -> void:
	var ui: DungeonUi = _fixture()
	var source: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var adjacent: Cell = ui.world.level.cells[ORIGIN + NORTH]
	source.room_content = RoomCatalog.RoomContent.SPRING_TRAP
	source.room_inventory = [ObjectCatalog.Objects.STING_SWORD, ObjectCatalog.Objects.WOODEN_SHIELD, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.HEALTH_POTION]
	var source_items: Array[int] = source.room_inventory.duplicate()
	adjacent.room_content = RoomCatalog.RoomContent.PIT
	adjacent.room_inventory = [ObjectCatalog.Objects.HEALTH_POTION]
	var player_position: Vector3 = ui.world.player.global_position
	var player_health: int = ui.world.player.combat.health
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_deliver(ui.player_dice_tray, [6, 6, 6])
	ui.world.player._process(10.0)
	await get_tree().create_timer(0.05).timeout
	assert(ui.world.player.global_position.is_equal_approx(player_position))
	assert(ui.world.player.combat.health == player_health and not ui.world.player.is_dead)
	assert(not ui.world.player.trap_roll_pending and not ui.world.player.chest_roll_pending)
	assert(not source.monster_placeholder.visible and not adjacent.monster_placeholder.visible)
	assert(source.room_content == RoomCatalog.RoomContent.SPRING_TRAP)
	assert(source.room_inventory == source_items and source.treasures_remaining == 2)
	assert(adjacent.room_content == RoomCatalog.RoomContent.PIT)
	assert(adjacent.room_inventory == [ObjectCatalog.Objects.HEALTH_POTION] and adjacent.treasures_remaining == 0)
	assert(ui.world.level.metadata.monsters[7].killed == 1)
	await _dispose(ui)


func test_remote_loot_duplicates_advance_and_cancellation_discards_queued_request() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _monster(ui, ORIGIN + NORTH * 2)
	var requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: requests[0] += 1)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_deliver(ui.player_dice_tray, [6, 6, 6])
	assert(ui.world.selection.selected_cell == target and requests[0] == 1)
	assert(not ui.world.selection.select_cell(ORIGIN + Vector2i.LEFT))
	await get_tree().create_timer(0.05).timeout
	assert(requests[0] == 2)
	_deliver(ui.player_dice_tray, [6, 5])
	assert(requests[0] == 3 and target.room_inventory.size() == 1)
	_deliver(ui.player_dice_tray, [6, 5])
	assert(requests[0] == 3 and target.room_inventory.size() == 2)
	assert(target.room_inventory == [ObjectCatalog.Objects.GREAT_STEEL_AXE, ObjectCatalog.Objects.ICE_STAFF])
	assert(not ui.world.player.chest_roll_pending)
	assert(ui.world.selection.selected_cell == target)
	assert(ui.room_hud._room_cards[0].visible and ui.room_hud._room_cards[1].visible)
	assert(ui.room_hud._room_cards[0].activation_button.disabled)
	assert(not ui.world.player.pick_up_room_object(target.room_inventory[0]))
	await _dispose(ui)
	ui = _fixture()
	target = _monster(ui, ORIGIN + NORTH * 2)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_deliver(ui.player_dice_tray, [6, 6, 6])
	ui.world.player.cancel_chest_roll()
	await get_tree().create_timer(0.05).timeout
	assert(not ui.world.player.chest_roll_pending and not ui.player_dice_tray.busy)
	assert(target.room_inventory.is_empty() and target.treasures_remaining == 2)
	await _dispose(ui)


func test_leaving_scene_during_walk_kills_bound_tween() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.ranged_attack.monster_walk_speed = 5.0
	var source: Cell = _monster(ui, ORIGIN + NORTH * 3)
	var landing: Cell = ui.world.level.cells[ORIGIN + NORTH]
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [1])
	var tween: Tween = ui.world.ranged_attack.traversal.current_cell._monster_walk_tween
	assert(ui.world.ranged_attack.traversal.current_cell.is_monster_walking)
	await _dispose(ui)
	assert(not tween.is_valid())


func test_first_round_restores_exact_hands_atomically_and_not_again_in_round_two() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.STING_SWORD, ObjectCatalog.Objects.WOODEN_SHIELD, ObjectCatalog.Objects.STEEL_ARMOR]:
		assert(Game.equip_object(index))
	var original: Dictionary = Game.character.equipment.duplicate()
	var target: Cell = _monster(ui, ORIGIN + NORTH)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_deliver(ui.player_dice_tray, [1])
	await _finish_approach(ui)
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW)
	ui.combat_dice_sequence.cancel()
	assert(ui.world.player.combat.round_number == 0)
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW)
	ui.world.player.combat.fight_round()
	_deliver(ui.player_dice_tray, [2, 2])
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW)
	var notifications: Array[int] = [0]
	Game.events.equipment_changed.connect(func() -> void:
		notifications[0] += 1
		assert(Game.character.equipment == original)
	, CONNECT_ONE_SHOT)
	_deliver(ui.enemy_dice_tray, [2, 2])
	assert(ui.world.player.combat.round_number == 1 and Game.character.equipment == original)
	assert(notifications[0] == 1)
	assert(Game.unequip_object(ObjectCatalog.Objects.STING_SWORD))
	var edited: Dictionary = Game.character.equipment.duplicate()
	ui.world.player.combat.fight_round()
	_deliver(ui.player_dice_tray, [2, 2])
	_deliver(ui.enemy_dice_tray, [2, 2])
	assert(Game.character.equipment == edited)
	await _dispose(ui)


func test_lethal_shot_and_cancel_restore_two_handed_original_without_melee() -> void:
	for lethal: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.equip_object(ObjectCatalog.Objects.GREAT_STEEL_AXE))
		var original: Dictionary = Game.character.equipment.duplicate()
		var target: Cell = _monster(ui, ORIGIN + NORTH)
		if lethal:
			target.monster = MonsterCatalog.MonsterDefinition.new("Débil", 1, 2, 0, target.monster.texture_path)
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		if lethal:
			_deliver(ui.player_dice_tray, [1])
		else:
			ui.player_dice_tray.roll_failed.emit("Interrupción")
		assert(Game.character.equipment == original)
		assert(not ui.world.player.combat.round_pending)
		await _dispose(ui)


func test_restore_does_not_resurrect_removed_hand_items() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	var target: Cell = _monster(ui, ORIGIN + NORTH)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(Game.remove_object(ObjectCatalog.Objects.STING_SWORD))
	ui.world.ranged_attack.cancel()
	assert(Game.character.equipment.is_empty())
	assert(ObjectCatalog.Objects.STING_SWORD not in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	ui.free()
	get_tree().paused = false
	await get_tree().create_timer(0.7).timeout
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	for child: Node in music.get_children():
		(child as AudioStreamPlayer).stop()
