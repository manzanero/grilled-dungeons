class_name RustyArmorTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const ARMOR = ObjectCatalog.Objects.RUSTY_ARMOR
var _helper: RangedAttackTest


func _fixture(equipped: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	assert(Game.add_object(ARMOR))
	if equipped:
		assert(Game.equip_object(ARMOR))
	return ui


func _begin(ui: DungeonUi) -> void:
	_helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and Game.can_change_equipment())


func test_outside_combat_removal_or_replacement_never_destroys_armor() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.character.armor == 1)
	assert(Game.unequip_object(ARMOR))
	assert(ARMOR in Game.character.inventory and Game.character.armor == 0)
	assert(Game.equip_object(ARMOR))
	assert(Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	assert(ARMOR in Game.character.inventory)
	assert(Game.character.equipment.armor == ObjectCatalog.Objects.STEEL_ARMOR)
	await _dispose(ui)


func test_manual_removal_and_replacement_during_combat_destroy_only_old_armor() -> void:
	for replace: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
		assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		var hands: int = Game.character.equipment.hand_1
		_begin(ui)
		if replace:
			assert(Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
			assert(Game.character.equipment.armor == ObjectCatalog.Objects.STEEL_ARMOR)
			assert(Game.character.armor == 1)
		else:
			assert(Game.unequip_object(ARMOR))
			assert(not Game.character.equipment.has("armor") and Game.character.armor == 0)
		assert(ARMOR not in Game.character.inventory)
		assert(Game.character.equipment.hand_1 == hands)
		assert(Game.character.equipment.shoes == ObjectCatalog.Objects.MAGIC_SANDALS)
		assert(ui.world.player.combat.active)
		await _dispose(ui)


func test_every_combat_ending_consumes_equipped_armor_but_not_inventory_only() -> void:
	for equipped: bool in [false, true]:
		for ending: String in ["victory", "escape", "defeat", "rescued"]:
			var ui: DungeonUi = _fixture(equipped)
			if ending == "rescued":
				assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			_begin(ui)
			if ending == "victory":
				Game.character.base_bonus = 100
				ui.world.player.combat.resolve_round([6, 6], [1, 1])
			elif ending == "escape":
				ui.world.player.combat.escape()
			else:
				Game.character.health = 1
				Game.character.base_bonus = -100
				ui.world.player.combat.resolve_round([1, 1], [6, 6])
			assert(ui.world.player.combat.outcome == ending)
			assert((ARMOR not in Game.character.inventory) == equipped)
			assert(not Game.character.equipment.has("armor") and Game.character.armor == 0)
			if ending != "escape":
				assert(ui.world.player.combat.last_round.protection == (1 if equipped else 0))
			if ending == "rescued":
				assert(ui.world.player.combat.health == 1 and not ui.world.player.is_dead)
			await _dispose(ui)


func test_roll_blocks_removal_replacement_and_cancelled_round_does_not_consume() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.world.player.combat.fight_round()
	assert(not Game.unequip_object(ARMOR))
	assert(not Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	assert(ARMOR in Game.character.inventory and Game.character.armor == 1)
	ui.combat_dice_sequence.cancel()
	assert(ui.world.player.combat.active and ARMOR in Game.character.inventory)
	assert(Game.unequip_object(ARMOR))
	assert(ARMOR not in Game.character.inventory)
	await _dispose(ui)


func test_environmental_death_or_rescue_is_not_a_combat_and_preserves_armor() -> void:
	for rescued: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		if rescued:
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		ui.world.player.combat.apply_environment_damage(200, "Peligro mortal")
		assert(ARMOR in Game.character.inventory and Game.character.equipment.armor == ARMOR)
		assert(ui.world.player.combat.outcome == ("rescued" if rescued else "defeat"))
		await _dispose(ui)


func test_lethal_ranged_shot_without_melee_does_not_consume_armor() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	target.monster_health = 1
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	assert(not ui.world.player.combat.active and ui.world.player.chest_roll_pending)
	assert(ARMOR in Game.character.inventory and Game.character.armor == 1)
	await _dispose(ui)


func test_armor_equipped_mid_combat_is_consumed_on_escape_and_description_is_explicit() -> void:
	var ui: DungeonUi = _fixture(false)
	_begin(ui)
	assert(Game.equip_object(ARMOR))
	assert(Game.character.armor == 1)
	ui.world.player.combat.escape()
	assert(ARMOR not in Game.character.inventory and Game.character.armor == 0)
	var description: String = ObjectCatalog.get_object_by_index(ARMOR).description
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
