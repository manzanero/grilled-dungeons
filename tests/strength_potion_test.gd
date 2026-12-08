class_name StrengthPotionTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const POTION = ObjectCatalog.Objects.STRENGTH_POTION
var _helper: RangedAttackTest


func _fixture(with_potion: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	if with_potion:
		assert(Game.add_object(POTION))
	return ui


func _begin(ui: DungeonUi, bonus: int = 2) -> void:
	var cell: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	cell.monster = MonsterCatalog.MonsterDefinition.new("Guardia de prueba", 12, 2, bonus, MonsterCatalog.get_by_index(1).texture_path)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and Game.can_change_equipment())


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	ui.world.player.combat.fight_round()
	assert(ui.player_dice_tray._count == ui.world.player.combat.player_dice_count)
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func _click(ui: DungeonUi) -> void:
	var card: ObjectCard = ui.player_hud._inventory_cards[0]
	card._on_hold_started()
	card._on_activation_button_pressed()


func test_only_combat_start_or_between_rounds_and_ui_consumes_one_unique_potion() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.drink_strength_potion())
	_click(ui)
	assert(Game.character.inventory.count(POTION) == 1)
	assert(ui.world.player.combat.player_dice_count == 2)
	assert(not ui.player_hud._inventory_cards[0].activated)
	_begin(ui)
	_click(ui)
	assert(POTION not in Game.character.inventory)
	assert(ui.world.player.combat.player_dice_count == 3)
	assert(not ui.player_dice_tray.busy and not ui.world.player.combat.round_pending)
	assert(not ui.world.player.drink_strength_potion())
	assert(ui.world.player.combat.player_dice_count == 3 and Game.character.equipment.is_empty())
	await _dispose(ui)
	ui = _fixture(false)
	_begin(ui)
	assert(not ui.world.player.drink_strength_potion())
	assert(ui.world.player.combat.player_dice_count == 2)
	await _dispose(ui)


func test_between_rounds_preserves_encounter_equipment_and_existing_results() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	_round(ui, [3, 3], [2, 2])
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 1)
	var enemy: MonsterCatalog.MonsterDefinition = ui.world.player.combat.enemy
	var position: Vector3 = ui.world.player.global_position
	var result: Dictionary = ui.world.player.combat.last_round.duplicate(true)
	var summary: String = ui.world.player.combat.roll_summary
	assert(ui.world.player.drink_strength_potion())
	assert(ui.world.player.combat.player_dice_count == 3 and Game.character.inventory.is_empty())
	assert(ui.world.player.combat.enemy == enemy and ui.world.player.combat.enemy_health == 6)
	assert(ui.world.player.global_position == position and Game.character.equipment.is_empty())
	assert(ui.world.player.combat.round_number == 1 and ui.world.player.combat.last_round == result)
	assert(ui.world.player.combat.roll_summary == summary and not ui.combat_dice_sequence.busy)
	_round(ui, [1, 1, 1], [6, 6])
	assert(ui.world.player.combat.health == 91 and ui.world.player.combat.round_number == 2)
	assert(ui.world.player.combat.last_round.player_total == 6)
	await _dispose(ui)


func test_cancelled_round_keeps_the_three_dice_effect_without_refunding_potion() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(ui.world.player.drink_strength_potion())
	ui.world.player.combat.fight_round()
	assert(ui.player_dice_tray._count == 3 and ui.player_dice_tray.roller.dices.size() == 3)
	assert(ui.player_dice_tray.roller.rolling and ui.player_dice_tray.busy)
	ui.combat_dice_sequence.cancel()
	assert(ui.world.player.combat.strength_dice == 1 and Game.character.inventory.is_empty())
	_round(ui, [1, 1, 1], [6, 6])
	assert(ui.world.player.combat.health == 91 and ui.world.player.combat.last_round.player_dice.size() == 3)
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.player_dice_count == 2)
	await _dispose(ui)


func test_every_combat_ending_clears_effect_without_consuming_other_potions() -> void:
	for ending: String in ["victory", "escape", "defeat", "rescued"]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
		if ending == "rescued":
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		_begin(ui)
		assert(ui.world.player.drink_strength_potion())
		var observed: Array[int] = []
		var combat: CombatEncounter = ui.world.player.combat
		combat.finished.connect(func(_outcome: String) -> void: observed.append(combat.player_dice_count))
		if ending == "escape":
			combat.escape()
		elif ending == "victory":
			Game.character.base_bonus = 100
			combat.resolve_round([6, 6, 6], [1, 1])
		else:
			combat.health = 1
			Game.character.base_bonus = -100
			combat.resolve_round([1, 1, 1], [6, 6])
		assert(combat.outcome == ending and not combat.active)
		assert(combat.player_dice_count == 2 and observed == [2])
		assert(POTION not in Game.character.inventory)
		assert(ObjectCatalog.Objects.HEALTH_POTION in Game.character.inventory)
		if ending == "rescued":
			assert(combat.health == 1 and not ui.world.player.is_dead)
		if combat.health > 0:
			combat.begin(MonsterCatalog.get_by_index(1))
			assert(combat.player_dice_count == 2 and combat.strength_dice == 0)
		await _dispose(ui)


func test_pending_actions_dice_decisions_movement_pause_and_death_never_spend_potion() -> void:
	for mode: int in range(17):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var player: Player = ui.world.player
		match mode:
			0: player.combat.fight_round()
			1: assert(ui.player_dice_tray.request_roll(2))
			2: assert(ui.enemy_dice_tray.request_roll(2))
			3:
				player.combat.health = 40
				assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
				assert(player.health_potion.try_use())
			4: get_tree().paused = true
			5: player.is_moving = true
			6: player._approaching_encounter = true
			7: player.monster_travel_pending = true
			8: player.ranged_roll_pending = true
			9: player.trap_roll_pending = true
			10: player.chest_roll_pending = true
			11: player.is_completed = true
			12: player.combat.health = 0
			13: player.is_building = true
			14: player.is_drawing_room = true
			15:
				assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
				_round(ui, [1, 1], [6, 6])
				assert(ui.damage_choice.pending)
			16:
				assert(Game.add_object(ObjectCatalog.Objects.WITCH_DICE))
				_round(ui, [1, 1], [6, 6])
				assert(ui.damage_choice.pending)
		assert(not player.drink_strength_potion())
		assert(Game.character.inventory.count(POTION) == 1 and player.combat.strength_dice == 0)
		get_tree().paused = false
		await _dispose(ui)


func test_duplicate_add_and_pickup_are_rejected_but_drop_then_pickup_is_allowed() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	assert(not Game.add_object(POTION))
	assert(Game.character.inventory.count(POTION) == 1)
	player.current_cell.room_inventory.append(POTION)
	assert(not player.pick_up_room_object(POTION))
	assert(Game.character.inventory.count(POTION) == 1 and player.current_cell.room_inventory == [POTION])
	player.current_cell.room_inventory.clear()
	assert(player.drop_object(POTION))
	assert(POTION not in Game.character.inventory and player.current_cell.room_inventory == [POTION])
	assert(player.pick_up_room_object(POTION))
	assert(Game.character.inventory.count(POTION) == 1 and player.current_cell.room_inventory.is_empty())
	await _dispose(ui)


func test_owned_strength_reward_including_cached_chest_result_requires_a_new_physical_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var cell: Cell = player.current_cell
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.chest_object_index = POTION
	assert(player.open_chest())
	assert(player.chest_roll_pending and ui.player_dice_tray.busy)
	_helper._deliver(ui.player_dice_tray, [3, 2])
	assert(player.chest_roll_pending and ui.player_dice_tray.busy)
	assert(cell.room_inventory.is_empty() and Game.character.inventory.count(POTION) == 1)
	_helper._deliver(ui.player_dice_tray, [2, 6])
	assert(not player.chest_roll_pending and cell.room_inventory == [ObjectCatalog.Objects.IRON_AXE])
	assert(Game.character.inventory.count(POTION) == 1)
	await _dispose(ui)


func test_floor_and_remote_strength_duplicates_reroll_without_consuming_treasure() -> void:
	for remote: bool in [false, true]:
		var ui: DungeonUi = _fixture(remote)
		var player: Player = ui.world.player
		var target: Cell = ui.world.level.cells[player.grid_position + Vector2i.UP * 2] if remote else player.current_cell
		target.room_inventory.append(POTION)
		target.treasures_remaining = 1
		if remote:
			assert(player.open_ranged_treasures(target))
			await get_tree().create_timer(0.03).timeout
		else:
			assert(player.open_monster_treasures())
		_helper._deliver(ui.player_dice_tray, [3, 2])
		assert(target.room_inventory == [POTION] and target.treasures_remaining == 1)
		assert(player.chest_roll_pending and ui.player_dice_tray.busy)
		_helper._deliver(ui.player_dice_tray, [2, 6])
		assert(target.room_inventory == [POTION, ObjectCatalog.Objects.IRON_AXE])
		assert(target.treasures_remaining == 0 and not player.chest_roll_pending)
		assert(Game.character.inventory.count(POTION) == (1 if remote else 0))
		if remote:
			assert(not player.pick_up_room_object(POTION))
		await _dispose(ui)


func test_pendant_rerolls_only_one_of_three_dice_then_witch_preserves_all_three() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	assert(Game.add_object(ObjectCatalog.Objects.WITCH_DICE))
	_begin(ui, 20)
	assert(ui.world.player.drink_strength_potion())
	_round(ui, [1, 5, 6], [5, 5])
	assert(ui.damage_choice.pending and not ui.combat_dice_sequence.witch.pending)
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	for index: int in range(1, 3):
		var die: Dice = ui.player_dice_tray.roller.dices[index] as Dice
		assert(die.freeze and not die.rolling)
		assert(int(ui.player_dice_tray.roller.result[die.name]) == [1, 5, 6][index])
	_helper._deliver(ui.player_dice_tray, [6, 5, 6])
	await get_tree().create_timer(0.03).timeout
	assert(ui.damage_choice.pending)
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.03).timeout
	assert(ui.enemy_dice_tray._count == 2 and ui.player_dice_tray._count == 3)
	_helper._deliver(ui.enemy_dice_tray, [1, 1])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.last_round.player_dice == [6, 5, 6])
	assert(ui.world.player.combat.last_round.player_total == 17)
	assert(ui.world.player.combat.health == 94 and ui.world.player.combat.player_dice_count == 3)
	assert(ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory)
	await _dispose(ui)


func test_health_potion_is_compatible_in_both_orders_and_description_describes_coexistence() -> void:
	for heal_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
		ui.world.player.combat.health = 40
		_begin(ui)
		if not heal_first:
			assert(ui.world.player.drink_strength_potion())
		assert(ui.world.player.health_potion.try_use())
		assert(ui.player_dice_tray._count == 2 and ui.player_dice_tray._result_bonuses.is_empty())
		_helper._deliver(ui.player_dice_tray, [3, 4])
		assert(ui.world.player.combat.health == 47)
		if heal_first:
			assert(ui.world.player.drink_strength_potion())
		assert(ui.world.player.combat.player_dice_count == 3)
		assert(Game.character.inventory.is_empty())
		_round(ui, [1, 1, 1], [6, 6])
		assert(ui.world.player.combat.health == 39 and ui.world.player.combat.player_dice_count == 3)
		var description: String = ObjectCatalog.get_object_by_index(POTION).description
		assert(description.contains("comienzo o entre asaltos") and description.contains("coexistir"))
		assert(not description.contains("Puedes llevar varias"))
		await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
