class_name HealthPotionTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const POTION = ObjectCatalog.Objects.HEALTH_POTION
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.health = 40
	assert(Game.add_object(POTION))
	return ui


func test_all_36_physical_dice_pairs_heal_their_sum_without_bonuses() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.base_bonus = 50
	for first: int in range(1, 7):
		for second: int in range(1, 7):
			Game.character.health = 1
			if POTION not in Game.character.inventory:
				assert(Game.add_object(POTION))
			assert(ui.world.player.health_potion.try_use())
			assert(ui.player_dice_tray._count == 2 and ui.player_dice_tray.roller.rolling)
			assert(ui.player_dice_tray._result_bonuses.is_empty())
			_helper._deliver(ui.player_dice_tray, [first, second])
			assert(ui.world.player.combat.health == 1 + first + second)
			assert(POTION not in Game.character.inventory)
			assert(not ui.world.player.health_potion.pending and not ui.world.player.combat.healing_roll_pending)
			await get_tree().process_frame
	await _dispose(ui)


func test_cap_and_full_health_rejection_do_not_waste_potion_or_touch_active_dice() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.health = 98
	assert(ui.world.player.health_potion.try_use())
	_helper._deliver(ui.player_dice_tray, [6, 6])
	assert(ui.world.player.combat.health == 99)
	assert(Game.add_object(POTION))
	var generation: int = ui.player_dice_tray._generation
	assert(not ui.world.player.health_potion.try_use())
	assert(POTION in Game.character.inventory and ui.player_dice_tray._generation == generation)
	assert(ui.player_hud.current_health_label.text == "99")
	await _dispose(ui)


func test_between_rounds_preserves_encounter_equipment_round_and_rolls() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var monster: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	player.combat.resolve_round([3, 3], [2, 2])
	var enemy: MonsterCatalog.MonsterDefinition = player.combat.enemy
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var position: Vector3 = player.global_position
	var enemy_health: int = player.combat.enemy_health
	var round_number: int = player.combat.round_number
	var last_round: Dictionary = player.combat.last_round.duplicate(true)
	var roll_summary: String = player.combat.roll_summary
	assert(player.health_potion.try_use())
	assert(not player.move_to_adjacent(Vector2i.DOWN))
	assert(not Game.equip_object(ObjectCatalog.Objects.WOODEN_SHIELD))
	player.combat.fight_round()
	player.combat.escape()
	player.combat.resolve_round([1, 1], [6, 6])
	assert(not player.combat.round_pending and player.combat.health == 40)
	_helper._deliver(ui.player_dice_tray, [3, 5])
	assert(player.combat.health == 48 and player.combat.active)
	assert(player.global_position == position and Game.character.equipment == equipment)
	assert(player.combat.enemy == enemy and player.combat.enemy_health == enemy_health)
	assert(monster.get_encounter_health() == enemy_health)
	assert(player.combat.round_number == round_number and player.combat.last_round == last_round)
	assert(player.combat.roll_summary == roll_summary and not ui.combat_dice_sequence.busy)
	player.combat.fight_round()
	assert(player.combat.round_pending and ui.player_dice_tray._result_bonuses == [Game.character.base_bonus + Game.character.bonus])
	await _dispose(ui)


func test_invalid_failed_cancelled_and_late_results_never_consume_or_heal() -> void:
	var ui: DungeonUi = _fixture()
	for values: Array in [[], [1], [7, 2], [0, 6], [1, 2, 3]]:
		var dice: Array[int] = []
		dice.assign(values)
		assert(ui.world.player.health_potion.try_use())
		_helper._deliver(ui.player_dice_tray, dice)
		assert(POTION in Game.character.inventory and ui.world.player.combat.health == 40)
		assert(not ui.world.player.health_potion.pending)
	assert(ui.world.player.health_potion.try_use())
	ui.player_dice_tray.roll_failed.emit("Prueba")
	assert(not ui.world.player.health_potion.pending)
	assert(ui.world.player.health_potion.try_use())
	ui.player_dice_tray.cancel_roll()
	_helper._deliver(ui.player_dice_tray, [6, 6])
	assert(POTION in Game.character.inventory and ui.world.player.combat.health == 40)
	assert(Game.can_change_equipment())
	await _dispose(ui)


func test_pending_action_blocks_movement_loot_equipment_and_second_use() -> void:
	var ui: DungeonUi = _fixture()
	assert(ui.world.player.health_potion.try_use())
	var generation: int = ui.player_dice_tray._generation
	assert(not ui.world.player.health_potion.try_use())
	assert(ui.player_dice_tray._generation == generation)
	assert(not Game.can_change_equipment())
	assert(not ui.world.player.move_to_adjacent(Vector2i.UP))
	assert(not ui.world.player.drop_object(POTION))
	assert(not ui.world.selection.select_cell(ui.world.player.grid_position + Vector2i.UP))
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(Game.can_change_equipment())
	await _dispose(ui)


func test_rejections_for_movement_traps_combat_rolls_pause_and_death_are_side_effect_free() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player.is_moving = true
	assert(not player.health_potion.try_use())
	player.is_moving = false
	player.trap_roll_pending = true
	assert(not player.health_potion.try_use())
	player.trap_roll_pending = false
	player.combat.round_pending = true
	assert(not player.health_potion.try_use())
	player.combat.round_pending = false
	get_tree().paused = true
	assert(not player.health_potion.try_use())
	get_tree().paused = false
	player.combat.health = 0
	assert(not player.health_potion.try_use())
	assert(POTION in Game.character.inventory and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_ui_click_starts_use_instead_of_equipping_and_scene_cancel_invalidates_result() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud._on_object_equipped(POTION, true)
	assert(ui.world.player.health_potion.pending)
	assert(Game.character.equipment.is_empty())
	ui.world.player.health_potion.cancel()
	_helper._deliver(ui.player_dice_tray, [6, 6])
	assert(ui.world.player.combat.health == 40 and POTION in Game.character.inventory)
	assert(ui.world.player.health_potion.try_use())
	var combat: CombatEncounter = ui.world.player.combat
	ui.world.player.health_potion.free()
	assert(not combat.healing_roll_pending)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
