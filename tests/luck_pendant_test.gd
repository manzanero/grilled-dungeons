class_name LuckPendantTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture(pendant: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._visited_cells.clear()
	ui.world.player._visited_cells.append(ui.world.player.current_cell)
	if pendant:
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	return ui


func _combat(ui: DungeonUi) -> void:
	var cell: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	ui.world.player._encounter_cell = cell
	ui.world.player.combat.begin(cell.monster)
	ui.world.player.combat.fight_round()


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func test_no_offer_without_pendant_or_when_winning_tied_or_protected() -> void:
	for mode: int in range(4):
		var ui: DungeonUi = _fixture(mode != 0)
		_combat(ui)
		if mode == 0:
			_round(ui, [1, 1], [6, 6])
		elif mode == 1:
			_round(ui, [6, 6], [1, 1])
		elif mode == 2:
			_round(ui, [2, 4], [2, 2]) # Both totals are 6, without a critical.
		else:
			Game.character.armor = 30
			_round(ui, [1, 1], [6, 6])
		assert(not ui.luck_pendant.pending and not ui.luck_pendant.dialog.visible)
		assert(ui.world.player.combat.round_number == 1)
		assert(ui.world.player.combat.health == (89 if mode == 0 else 99))
		await _dispose(ui)


func test_accept_rerolls_only_lowest_keeps_enemy_and_resolves_once_per_combat() -> void:
	var ui: DungeonUi = _fixture()
	_combat(ui)
	_round(ui, [1, 5], [5, 5])
	assert(ui.damage_choice.pending and ui.damage_choice.visible)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 0)
	assert(not Game.can_change_equipment())
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.luck_used)
	var untouched: Dice = ui.player_dice_tray.roller.dices[1] as Dice
	assert(untouched.freeze and not untouched.rolling)
	assert(ui.player_dice_tray.roller.result[untouched.name] == 5)
	assert(ui.enemy_dice_tray.last_values == [5, 5])
	_helper._deliver(ui.player_dice_tray, [6, 5])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 98 and ui.world.player.combat.round_number == 1)
	assert(ui.world.player.combat.last_round.player_dice == [6, 5])
	assert(not ui.luck_pendant.pending)
	ui.world.player.combat.fight_round()
	_round(ui, [1, 1], [6, 6])
	assert(not ui.luck_pendant.pending and ui.world.player.combat.health == 88)
	await _dispose(ui)


func test_new_result_is_mandatory_even_if_worse_and_ties_choose_first_die() -> void:
	var ui: DungeonUi = _fixture()
	_combat(ui)
	_round(ui, [4, 5], [6, 6])
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [1, 5])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 91)
	await _dispose(ui)
	ui = _fixture()
	_combat(ui)
	_round(ui, [2, 2], [6, 6])
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	assert(ui.player_dice_tray.roller.result.has((ui.player_dice_tray.roller.dices[1] as Dice).name))
	_helper._deliver(ui.player_dice_tray, [6, 2])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.last_round.player_dice == [6, 2])
	await _dispose(ui)


func test_declining_does_not_spend_use_and_new_combat_resets_use() -> void:
	var ui: DungeonUi = _fixture()
	_combat(ui)
	_round(ui, [1, 5], [5, 5])
	ui.damage_choice.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 93 and not ui.world.player.combat.luck_used)
	ui.world.player.combat.fight_round()
	_round(ui, [1, 5], [5, 5])
	assert(ui.damage_choice.pending)
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [6, 5])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.luck_used)
	var enemy: MonsterCatalog.MonsterDefinition = ui.world.player.combat.enemy
	ui.world.player.combat.escape()
	ui.world.player.combat.begin(enemy)
	assert(not ui.world.player.combat.luck_used)
	await _dispose(ui)


func _enter(ui: DungeonUi, content: RoomCatalog.RoomContent) -> void:
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_content = content
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)


func test_pit_only_offers_on_forced_retreat_result_and_reroll_can_save_player() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		_enter(ui, RoomCatalog.RoomContent.PIT)
		_helper._deliver(ui.player_dice_tray, [face])
		if face <= 2:
			assert(ui.luck_pendant.pending and not ui.world.player.is_dead)
			ui.luck_pendant.accept()
			await get_tree().create_timer(0.03).timeout
			_helper._deliver(ui.player_dice_tray, [6])
			await get_tree().create_timer(0.03).timeout
		assert(not ui.world.player.is_dead and ui.world.player.combat.health == 99)
		assert(not ui.luck_pendant.pending and not ui.world.player.trap_roll_pending)
		await _dispose(ui)


func test_trap_reroll_still_hurts_if_result_stays_low_and_reentry_allows_use() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui, RoomCatalog.RoomContent.SPEAR_TRAP)
	_helper._deliver(ui.player_dice_tray, [2])
	assert(ui.luck_pendant.pending and ui.world.player.combat.health == 99)
	ui.luck_pendant.accept()
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [1])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 97 and not ui.luck_pendant.pending)
	assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
	ui.world.player._process(10.0)
	_enter(ui, RoomCatalog.RoomContent.SPEAR_TRAP)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.luck_pendant.pending)
	ui.luck_pendant.decline()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 95)
	await _dispose(ui)


func test_cancel_invalidates_popup_and_queued_physical_roll_or_damage() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui, RoomCatalog.RoomContent.PIT)
	_helper._deliver(ui.player_dice_tray, [1])
	ui.luck_pendant.accept()
	ui.world.player.cancel_trap_roll(true)
	await get_tree().create_timer(0.03).timeout
	assert(not ui.luck_pendant.pending and not ui.luck_pendant.dialog.visible)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(not ui.world.player.is_dead and ui.world.player.combat.health == 99)
	await _dispose(ui)
	ui = _fixture()
	_combat(ui)
	_round(ui, [1, 1], [6, 6])
	ui.damage_choice.decline()
	ui.combat_dice_sequence.cancel()
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 99 and not ui.luck_pendant.pending)
	await _dispose(ui)


func test_safe_trap_faces_never_offer_and_rockfall_damage_can_be_rerolled() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui, RoomCatalog.RoomContent.SPRING_TRAP)
	_helper._deliver(ui.player_dice_tray, [4])
	assert(not ui.luck_pendant.pending and ui.world.player.combat.health == 99)
	await _dispose(ui)
	ui = _fixture()
	_enter(ui, RoomCatalog.RoomContent.TREASSURE)
	var source: Cell = ui.world.player.current_cell
	assert(ui.world.player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	ui.world.player._process(10.0)
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [6])
	assert(ui.luck_pendant.pending and ui.world.player.combat.health == 99)
	ui.luck_pendant.accept()
	await get_tree().create_timer(0.03).timeout
	_helper._deliver(ui.player_dice_tray, [1])
	await get_tree().create_timer(0.03).timeout
	assert(ui.world.player.combat.health == 98 and source.is_rockfall)
	assert(not ui.luck_pendant.pending and not ui.world.player.trap_roll_pending)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
