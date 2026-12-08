class_name WitchDiceTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture(pendant: bool = false, witch: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	if pendant:
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	if witch:
		assert(Game.add_object(ObjectCatalog.Objects.WITCH_DICE))
	return ui


func _combat(ui: DungeonUi, count: int = 2) -> void:
	var cell: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	cell.monster = MonsterCatalog.MonsterDefinition.new("Monstruo de prueba", 12, count, 2, MonsterCatalog.get_by_index(1).texture_path)
	ui.world.player._encounter_cell = cell
	ui.world.player.combat.begin(cell.monster)
	ui.world.player.combat.fight_round()


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func test_shared_choice_and_receiving_damage_keep_items_and_original_results() -> void:
	var ui: DungeonUi = _fixture(true)
	_combat(ui)
	_round(ui, [1, 5], [5, 5])
	assert(ui.damage_choice.pending and ui.damage_choice.options.size() == 2)
	assert(not ui.luck_pendant.pending and not ui.combat_dice_sequence.witch.pending)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 0)
	assert(not Game.can_change_equipment())
	assert(not Game.equip_object(ObjectCatalog.Objects.IRON_AXE))
	assert(not ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.health == 99)
	ui.damage_choice.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 93 and ui.world.player.combat.round_number == 1)
	assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
	assert(not ui.world.player.combat.luck_used)
	assert(ui.world.player.combat.last_round.player_dice == [1, 5])
	assert(ui.world.player.combat.last_round.monster_dice == [5, 5])
	await _dispose(ui)


func test_pendant_avoiding_damage_skips_witch_offer_without_spending_item() -> void:
	var ui: DungeonUi = _fixture(true)
	_combat(ui)
	_round(ui, [1, 6], [3, 3])
	assert(ui.damage_choice.pending and not ui.combat_dice_sequence.witch.pending)
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [6, 6])
	await get_tree().create_timer(0.03).timeout
	assert(not ui.combat_dice_sequence.witch.pending)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 1)
	assert(ui.world.player.combat.luck_used)
	assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
	await _dispose(ui)


func test_witch_uses_updated_pendant_dice_and_consumes_once_after_valid_red_reroll() -> void:
	var ui: DungeonUi = _fixture(true)
	_combat(ui)
	_round(ui, [1, 5], [5, 5])
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [6, 5])
	await get_tree().create_timer(0.03).timeout
	assert(ui.damage_choice.pending)
	assert(ui.damage_choice.dialog_text.contains("Perderás 1 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.03).timeout
	assert(ui.enemy_dice_tray.busy and not ui.player_dice_tray.busy)
	assert(ui.player_dice_tray.last_values == [6, 5])
	assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
	assert(not Game.can_change_equipment())
	_helper._deliver(ui.enemy_dice_tray, [1, 1])
	await get_tree().create_timer(0.03).timeout
	var result: Dictionary = ui.world.player.combat.last_round
	assert(result.player_dice == [6, 5] and result.monster_dice == [1, 1])
	assert(result.player_total == 11 and result.monster_total == 4)
	assert(ui.world.player.combat.enemy_health == 5 and ui.world.player.combat.health == 99)
	assert(ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory)
	assert(ui.world.player.combat.round_number == 1 and not ui.combat_dice_sequence.busy)
	var late_values: Array[int] = [6, 6]
	ui.enemy_dice_tray.result_ready.emit(late_values)
	assert(ui.world.player.combat.round_number == 1 and not ui.luck_pendant.pending)
	await _dispose(ui)


func test_no_offer_without_item_or_when_winning_tied_or_fully_protected() -> void:
	for mode: int in range(4):
		var ui: DungeonUi = _fixture(false, mode != 0)
		_combat(ui)
		if mode == 0:
			_round(ui, [1, 1], [6, 6])
		elif mode == 1:
			_round(ui, [6, 6], [1, 1])
		elif mode == 2:
			_round(ui, [2, 4], [2, 2])
		else:
			Game.character.armor = 30
			_round(ui, [1, 1], [6, 6])
		assert(not ui.combat_dice_sequence.witch.pending)
		assert(ui.world.player.combat.round_number == 1)
		assert(ui.world.player.combat.health == (89 if mode == 0 else 99))
		await _dispose(ui)


func test_all_one_to_four_monster_dice_are_rerolled_preserving_blue_and_bonuses() -> void:
	for count: int in range(1, 5):
		var ui: DungeonUi = _fixture()
		_combat(ui, count)
		var original: Array[int] = []
		var replacement: Array[int] = []
		for index: int in range(count):
			original.append(6)
			replacement.append(1)
		_round(ui, [1, 1], original)
		assert(ui.damage_choice.pending)
		ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
		await get_tree().create_timer(0.03).timeout
		assert(ui.enemy_dice_tray.busy and ui.enemy_dice_tray.roller.dices.size() == count)
		assert(ui.player_dice_tray.last_values == [1, 1])
		_helper._deliver(ui.enemy_dice_tray, replacement)
		await get_tree().create_timer(0.03).timeout
		assert(ui.world.player.combat.last_round.monster_dice == replacement)
		assert(ui.world.player.combat.last_round.monster_total == count + 2)
		assert(ui.world.player.combat.health == 99 - maxi(0, count - 2))
		assert(ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory)
		await _dispose(ui)


func test_witch_can_be_chosen_first_and_worse_result_reoffers_remaining_pendant() -> void:
	var ui: DungeonUi = _fixture(true)
	_combat(ui)
	_round(ui, [1, 1], [1, 2])
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.enemy_dice_tray, [6, 6])
	await get_tree().create_timer(0.03).timeout
	assert(ui.damage_choice.pending and ui.damage_choice.options == [ObjectCatalog.Objects.LUCK_PENDAT])
	assert(ui.damage_choice.dialog_text.contains("Perderás 10 de vida"))
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 0)
	assert(not ui.world.player.combat.luck_used)
	assert(ObjectCatalog.Objects.WITCH_DICE not in Game.character.inventory)
	ui.damage_choice.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 89 and ui.world.player.combat.round_number == 1)
	await _dispose(ui)


func test_cancelled_failed_invalid_and_late_rolls_do_not_consume_or_apply_damage() -> void:
	for mode: int in range(7):
		var ui: DungeonUi = _fixture()
		_combat(ui)
		_round(ui, [1, 1], [6, 6])
		if mode > 0:
			ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
		if mode > 1:
			await get_tree().create_timer(0.03).timeout
		if mode == 3:
			_helper._deliver(ui.enemy_dice_tray, [1, 1])
		if mode == 4:
			_helper._deliver(ui.enemy_dice_tray, [0, 2])
		elif mode == 5:
			_helper._deliver(ui.enemy_dice_tray, [3])
		elif mode == 6:
			ui.enemy_dice_tray.roll_failed.emit("Prueba de fallo físico")
		else:
			ui.combat_dice_sequence.cancel()
		await get_tree().create_timer(0.03).timeout
		var late_values: Array[int] = [1, 1]
		ui.enemy_dice_tray.result_ready.emit(late_values)
		assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 0)
		assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
		assert(not ui.combat_dice_sequence.busy and not ui.combat_dice_sequence.witch.pending)
		assert(not ui.damage_choice.visible)
		assert(not ui.world.player.combat.round_pending and not ui.enemy_dice_tray.busy)
		await _dispose(ui)


func test_declining_keeps_item_available_for_the_next_round() -> void:
	var ui: DungeonUi = _fixture()
	_combat(ui)
	_round(ui, [1, 1], [6, 6])
	ui.damage_choice.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 89)
	ui.world.player.combat.fight_round()
	_round(ui, [1, 1], [6, 6])
	assert(ui.damage_choice.pending and ui.world.player.combat.health == 89)
	ui.damage_choice.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 79)
	assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
	await _dispose(ui)


func test_environmental_damage_does_not_offer_witch_dice_and_description_explains_scope() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_content = RoomCatalog.RoomContent.SPEAR_TRAP
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.combat.health == 97)
	assert(not ui.combat_dice_sequence.witch.pending)
	assert(ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory)
	var description: String = ObjectCatalog.get_object_by_index(ObjectCatalog.Objects.WITCH_DICE).description
	assert(description.contains("perderías vida") and description.contains("monstruo"))
	assert(description.contains("aunque empeore") and description.contains("Se consumen"))
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
