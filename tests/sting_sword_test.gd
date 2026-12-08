class_name StingSwordTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const SWORD = ObjectCatalog.Objects.STING_SWORD
var _helper: RangedAttackTest


func _fixture(equipped: bool = true, second_hand: bool = false) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	assert(Game.add_object(SWORD))
	if second_hand:
		assert(Game.equip_object(ObjectCatalog.Objects.WOODEN_SHIELD))
	if equipped:
		assert(Game.equip_object(SWORD))
	return ui


func _begin(ui: DungeonUi, health: int = 12) -> Cell:
	var player: Player = ui.world.player
	var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	target.monster_health = health
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(player.combat.active)
	return target


func test_either_hand_adds_one_poison_to_winning_damage_not_combat_total() -> void:
	for second_hand: bool in [false, true]:
		var ui: DungeonUi = _fixture(true, second_hand)
		var target: Cell = _begin(ui)
		ui.world.player.combat.resolve_round([3, 3], [2, 2])
		var result: Dictionary = ui.world.player.combat.last_round
		assert(result.player_total == 13 and result.monster_total == 6)
		assert(result.critical and result.damage_to_monster == 8 and result.poison_damage == 1)
		assert(ui.world.player.combat.enemy_health == 4 and target.monster_health == 4)
		assert(ui.world.player.combat.summary.contains("veneno"))
		assert(SWORD in Game.character.inventory)
		await _dispose(ui)


func test_ties_losses_and_waiting_do_not_trigger_ongoing_poison() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	combat.resolve_round([2, 4], [2, 2])
	await get_tree().create_timer(0.1).timeout
	assert(combat.enemy_health == 10)
	combat.resolve_round([3, 2], [2, 2])
	assert(combat.last_round.player_total == combat.last_round.monster_total)
	assert(combat.enemy_health == 10 and combat.last_round.poison_damage == 0)
	combat.resolve_round([1, 1], [6, 6])
	assert(combat.last_round.damage_to_monster == 0 and combat.last_round.poison_damage == 0)
	assert(combat.enemy_health == 10 and combat.health == 90)
	await _dispose(ui)


func test_inventory_only_and_unequipping_remove_poison() -> void:
	var ui: DungeonUi = _fixture(false)
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	combat.resolve_round([4, 3], [2, 2])
	assert(combat.enemy_health == 11 and combat.last_round.poison_damage == 0)
	assert(Game.equip_object(SWORD))
	combat.resolve_round([2, 4], [2, 2])
	assert(combat.enemy_health == 9 and combat.last_round.poison_damage == 1)
	assert(Game.unequip_object(SWORD))
	combat.resolve_round([4, 3], [2, 2])
	assert(combat.enemy_health == 8 and combat.last_round.poison_damage == 0)
	await _dispose(ui)


func test_poison_kill_uses_normal_victory_fangs_loot_and_quota_once() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS))
	Game.character.health = 40
	var target: Cell = _begin(ui, 2)
	ui.world.player.combat.resolve_round([2, 4], [2, 2])
	assert(ui.world.player.combat.outcome == "victory")
	assert(ui.world.player.combat.last_round.poison_damage == 1)
	assert(target.get_encounter() == null and target.treasures_remaining == 2)
	assert(ui.world.player.combat.health == 41)
	assert(ui.world.level.metadata.monsters[7].killed == 1)
	ui.world.player.combat.resolve_round([3, 3], [2, 2])
	assert(ui.world.player.combat.health == 41 and ui.world.level.metadata.monsters[7].killed == 1)
	await _dispose(ui)


func test_ranged_spell_does_not_receive_melee_poison_even_while_sword_equipped() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.FIRE_BALL))
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	var count: int = ui.player_dice_tray._count
	var values: Array[int] = []
	for index: int in range(count):
		values.append(1)
	_helper._deliver(ui.player_dice_tray, values)
	assert(ui.world.ranged_attack.traversal.current_cell.monster_health == 12 - count)
	assert(not ui.world.player.combat.active)
	await _dispose(ui)


func test_physical_round_applies_poison_once_after_both_trays_and_description_is_updated() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.world.player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, [2, 4])
	assert(ui.world.player.combat.enemy_health == 12 and ui.world.player.combat.round_pending)
	_helper._deliver(ui.enemy_dice_tray, [2, 2])
	assert(ui.world.player.combat.enemy_health == 10)
	_helper._deliver(ui.enemy_dice_tray, [2, 2])
	assert(ui.world.player.combat.enemy_health == 10 and ui.world.player.combat.round_number == 1)
	var description: String = ObjectCatalog.get_object_by_index(SWORD).description
	assert(description.contains("veneno") and not description.contains("adyacentes"))
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
