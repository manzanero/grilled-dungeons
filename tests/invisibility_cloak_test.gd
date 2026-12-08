class_name InvisibilityCloakTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const CLOAK = ObjectCatalog.Objects.INVISIBILITY_CLOAK
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player.combat.health = 40
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	assert(Game.add_object(CLOAK))
	return ui


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián", 99, 2, 4, MonsterCatalog.get_by_index(1).texture_path)
	target.monster.treassure = 2
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active)
	return target


func test_faces_one_to_three_start_one_round_automatically_and_allow_retry() -> void:
	for face: int in [1, 2, 3]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _begin(ui)
		assert(ui.world.player.invisibility_cloak.try_use())
		_helper._deliver(ui.player_dice_tray, [face])
		assert(ui.world.player.combat.cloak_roll_pending)
		await get_tree().process_frame
		assert(ui.world.player.combat.round_pending)
		assert(not ui.world.player.invisibility_cloak.pending)
		assert(ui.combat_dice_sequence.phase == CombatDiceSequence.Phase.PLAYER)
		assert(ui.player_dice_tray.roller.dices.size() == 2)
		assert(ui.world.player.combat.round_number == 0 and ui.world.player.combat.health == 40)
		_helper._deliver(ui.player_dice_tray, [3, 3])
		_helper._deliver(ui.enemy_dice_tray, [3, 3])
		assert(ui.world.player.combat.round_number == 1 and ui.world.player.combat.health == 36)
		assert(target.get_encounter() != null and CLOAK in Game.character.inventory)
		assert(ui.world.player.invisibility_cloak.try_use())
		_helper._deliver(ui.player_dice_tray, [6])
		assert(ui.world.player.combat.outcome == "vanished")
		await _helper._dispose(ui)


func test_faces_four_to_six_remove_monster_without_rewards_or_item_end_effects() -> void:
	for face: int in [4, 5, 6]:
		var ui: DungeonUi = _fixture()
		for item: int in [ObjectCatalog.Objects.LOYAL_BEAR, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.VAMPIRE_FANGS]:
			assert(Game.add_object(item))
		for item: int in [ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD]:
			assert(Game.equip_object(item))
		var target: Cell = _begin(ui)
		target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
		var inventory: Array = Game.character.inventory.duplicate()
		var equipment: Dictionary = Game.character.equipment.duplicate()
		var counters: Dictionary = ui.world.level.metadata.monsters.duplicate(true)
		var outcomes: Array[String] = []
		ui.world.player.combat.finished.connect(func(outcome: String) -> void: outcomes.append(outcome))
		assert(ui.world.player.invisibility_cloak.try_use())
		assert(ui.player_dice_tray.roller.dices.size() == 1)
		_helper._deliver(ui.player_dice_tray, [face])
		assert(not ui.world.player.combat.active and ui.world.player.combat.outcome == "vanished")
		assert(outcomes == ["vanished"] and ui.world.player.combat.health == 40)
		assert(Game.character.inventory == inventory and Game.character.equipment == equipment)
		assert(Game.character.has_bear and ui.player_hud.bears_card.visible)
		assert(target.get_encounter() == null and target.treasures_remaining == 0)
		assert(target.room_inventory == [ObjectCatalog.Objects.IRON_AXE])
		assert(ui.world.level.metadata.monsters == counters)
		ui.world.player._process(10.0)
		assert(ui.world.player.current_cell == target and not ui.world.player.chest_roll_pending)
		assert(not ui.world.player.resolve_monster_defeat(target))
		_helper._deliver(ui.player_dice_tray, [6])
		assert(outcomes.size() == 1 and ui.world.player.combat.health == 40)
		await _helper._dispose(ui)


func test_temporary_effects_end_but_bear_armor_and_round_history_survive() -> void:
	var ui: DungeonUi = _fixture()
	for item: int in [ObjectCatalog.Objects.LOYAL_BEAR, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.STRENGTH_POTION, ObjectCatalog.Objects.FURY_POTION, ObjectCatalog.Objects.DRAGON_SCENT_POTION]:
		assert(Game.add_object(item))
	assert(Game.equip_object(ObjectCatalog.Objects.RUSTY_ARMOR))
	_begin(ui)
	ui.world.player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, [5, 5, 5])
	_helper._deliver(ui.enemy_dice_tray, [1, 1])
	var history: Dictionary = ui.world.player.combat.last_round.duplicate(true)
	assert(ui.world.player.drink_strength_potion())
	assert(ui.world.player.drink_fury_potion())
	assert(ui.world.player.drink_dragon_scent_potion())
	assert(ui.world.player.combat.player_dice_count == 4 and ui.world.player.combat.player_bonus == 4)
	assert(ui.world.player.invisibility_cloak.try_use())
	assert(ui.player_dice_tray.roller.dices.size() == 1)
	_helper._deliver(ui.player_dice_tray, [4])
	assert(ui.world.player.combat.strength_dice == 0 and not ui.world.player.combat.fury_active and not ui.world.player.combat.dragon_scent_active)
	assert(ui.world.player.combat.player_dice_count == 3 and ui.world.player.combat.player_bonus == 0)
	assert(ui.world.player.combat.last_round == history)
	assert(ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory and Game.character.has_bear)
	await _helper._dispose(ui)


func test_dragon_at_exit_relocated_and_catalog_identity_are_rejected() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
		target.monster = MonsterCatalog.get_by_index(0)
		Game.character.has_ring = true
		if mode == 0:
			target.is_exit = true
		elif mode == 1:
			var exit_cell: Cell = ui.world.level.cells[Vector2i.ZERO]
			exit_cell.is_exit = true
			target.dragon_origin = exit_cell
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		assert(ui.world.player.combat.active)
		assert(ui.world.player.invisibility_cloak.rejection_reason().contains("dragón"))
		assert(not ui.world.player.invisibility_cloak.try_use())
		assert(not ui.world.player.remove_monster_with_cloak())
		assert(not ui.player_dice_tray.busy and target.get_encounter() != null)
		await _helper._dispose(ui)


func test_pending_cloak_blocks_movement_equipment_other_actions_and_manual_rounds() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION))
	assert(ui.world.player.invisibility_cloak.try_use())
	assert(not ui.world.player.invisibility_cloak.try_use())
	assert(not ui.world.player.can_change_equipment())
	assert(not ui.world.player.move_to_adjacent(Vector2i.UP))
	assert(not ui.world.player.request_escape())
	assert(not ui.world.player.health_potion.try_use())
	assert(not ui.world.player.drink_strength_potion())
	assert(not ui.world.player.drop_object(CLOAK))
	ui.world.player.combat.fight_round()
	ui.world.player.combat.resolve_round([6, 6], [1, 1])
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.active and not ui.world.player.combat.round_pending and ui.world.player.combat.round_number == 0)
	ui.world.player.invisibility_cloak.cancel()
	assert(ui.world.player.can_change_equipment())
	await _helper._dispose(ui)


func test_invalid_results_failures_cancellation_and_late_results_are_inert() -> void:
	for mode: int in range(7):
		var ui: DungeonUi = _fixture()
		var target: Cell = _begin(ui)
		assert(ui.world.player.invisibility_cloak.try_use())
		match mode:
			0: _helper._deliver(ui.player_dice_tray, [])
			1: _helper._deliver(ui.player_dice_tray, [0])
			2: _helper._deliver(ui.player_dice_tray, [7])
			3: _helper._deliver(ui.player_dice_tray, [4, 6])
			4: ui.player_dice_tray.roll_failed.emit("prueba")
			5: ui.player_dice_tray.cancel_roll()
			6:
				_helper._deliver(ui.player_dice_tray, [1])
				ui.world.player.invisibility_cloak.cancel()
		await get_tree().process_frame
		assert(not ui.world.player.invisibility_cloak.pending and not ui.world.player.combat.cloak_roll_pending)
		_helper._deliver(ui.player_dice_tray, [6])
		assert(target.get_encounter() != null and ui.world.player.combat.active and ui.world.player.combat.round_number == 0)
		assert(not ui.world.player.combat.round_pending and ui.world.player.combat.health == 40)
		await _helper._dispose(ui)


func test_stale_encounters_item_removal_pause_and_enemy_changes_cancel() -> void:
	for mode: int in range(5):
		var ui: DungeonUi = _fixture()
		var target: Cell = _begin(ui)
		assert(ui.world.player.invisibility_cloak.try_use())
		match mode:
			0: Game.remove_object(CLOAK)
			1: ui.world.player.combat.enemy_health -= 1
			2: get_tree().paused = true
			3:
				ui.world.player.combat.active = false
				ui.world.player.combat.begin(target.monster)
			4: ui.world.player.global_position.x += 1.0
		_helper._deliver(ui.player_dice_tray, [6])
		assert(not ui.world.player.invisibility_cloak.pending and not ui.world.player.combat.cloak_roll_pending)
		assert(target.get_encounter() != null and ui.world.player.combat.active)
		assert(ui.world.player.combat.outcome.is_empty())
		await _helper._dispose(ui)


func test_automatic_failed_cloak_round_has_normal_death_and_sandals_effects() -> void:
	for rescue: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
		assert(Game.add_object(ObjectCatalog.Objects.RUSTY_ARMOR))
		assert(Game.equip_object(ObjectCatalog.Objects.RUSTY_ARMOR))
		if rescue:
			assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		_begin(ui)
		ui.world.player.combat.health = 1
		assert(ui.world.player.invisibility_cloak.try_use())
		_helper._deliver(ui.player_dice_tray, [1])
		await get_tree().process_frame
		_helper._deliver(ui.player_dice_tray, [1, 1, 1])
		_helper._deliver(ui.enemy_dice_tray, [6, 6])
		assert(ui.world.player.combat.outcome == ("rescued" if rescue else "defeat"))
		assert(not Game.character.has_bear and ObjectCatalog.Objects.RUSTY_ARMOR not in Game.character.inventory)
		assert(CLOAK in Game.character.inventory and not ui.world.player.invisibility_cloak.pending)
		await _helper._dispose(ui)


func test_hud_activation_and_outside_combat_rejection() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.invisibility_cloak.try_use())
	_begin(ui)
	ui.player_hud._on_object_equipped(CLOAK, true)
	assert(ui.world.player.invisibility_cloak.pending)
	assert(CLOAK not in Game.character.equipment.values())
	_helper._deliver(ui.player_dice_tray, [5])
	assert(ui.world.player.combat.outcome == "vanished" and CLOAK in Game.character.inventory)
	await _helper._dispose(ui)
