class_name MagicShieldTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const SHIELD = ObjectCatalog.Objects.MAGIC_SHIELD
const FANGS = ObjectCatalog.Objects.VAMPIRE_FANGS
var _helper: RangedAttackTest


func _fixture(equipped: bool = true, fangs: bool = false) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.health = 40
	assert(Game.add_object(SHIELD))
	if equipped:
		assert(Game.equip_object(SHIELD))
	if fangs:
		assert(Game.add_object(FANGS))
	return ui


func _melee(ui: DungeonUi, health: int = 1) -> Cell:
	var player: Player = ui.world.player
	var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	target.monster_health = health
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	return target


func test_either_hand_grants_two_armor_and_one_heal_before_loot_only_once() -> void:
	for second_hand: bool in [false, true]:
		var ui: DungeonUi = _fixture(false)
		if second_hand:
			assert(Game.add_object(ObjectCatalog.Objects.IRON_AXE))
			assert(Game.equip_object(ObjectCatalog.Objects.IRON_AXE))
		assert(Game.equip_object(SHIELD))
		assert(Game.character.armor == 2)
		assert(int(Game.character.equipment.get("hand_2" if second_hand else "hand_1", -1)) == SHIELD)
		var equipment: Dictionary = Game.character.equipment.duplicate()
		var target: Cell = _melee(ui)
		ui.world.player.combat.resolve_round([6, 6], [1, 1])
		assert(ui.world.player.combat.health == 41 and target.get_encounter() == null)
		assert(target.treasures_remaining == 2 and not ui.world.player.chest_roll_pending)
		assert(SHIELD in Game.character.inventory and Game.character.equipment == equipment)
		assert(ui.player_hud.current_health_label.text == "41")
		assert(not ui.world.player.resolve_monster_defeat(target))
		ui.world.player._on_combat_finished("victory")
		assert(ui.world.player.combat.health == 41)
		await _dispose(ui)


func test_inventory_only_unequipped_or_removed_shield_never_heals() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture(mode != 0)
		var target: Cell = _melee(ui)
		if mode == 1:
			assert(Game.unequip_object(SHIELD))
		elif mode == 2:
			assert(Game.remove_object(SHIELD))
		ui.world.player.combat.resolve_round([6, 6], [1, 1])
		assert(ui.world.player.combat.health == 40 and Game.character.armor == 0)
		assert(target.get_encounter() == null)
		await _dispose(ui)


func test_fangs_stack_and_both_heals_respect_maximum_health() -> void:
	for fangs: bool in [false, true]:
		for health: int in [40, 98, 99]:
			var ui: DungeonUi = _fixture(true, fangs)
			Game.character.health = health
			var target: Cell = _melee(ui)
			ui.world.player.combat.resolve_round([6, 6], [1, 1])
			assert(ui.world.player.combat.health == mini(99, health + (2 if fangs else 1)))
			assert(SHIELD in Game.character.inventory)
			assert(not ui.world.player.resolve_monster_defeat(target))
			await _dispose(ui)


func test_later_monsters_can_heal_again_but_equipping_after_a_kill_is_not_retroactive() -> void:
	var ui: DungeonUi = _fixture(false)
	var coordinates: Vector2i = ui.world.player.grid_position + Vector2i.UP
	var target: Cell = _helper._monster(ui, coordinates)
	assert(ui.world.player.resolve_monster_defeat(target))
	assert(Game.equip_object(SHIELD))
	assert(not ui.world.player.resolve_monster_defeat(target))
	assert(ui.world.player.combat.health == 40)
	for index: int in range(3):
		target = _helper._monster(ui, coordinates)
		assert(ui.world.player.resolve_monster_defeat(target))
		assert(ui.world.player.combat.health == 41 + index)
		assert(not ui.world.player.resolve_monster_defeat(target))
	await _dispose(ui)


func test_dragon_melee_and_spell_kills_heal_with_equipped_shield() -> void:
	for ranged: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var target: Cell = player.level.cells[player.grid_position + Vector2i.UP]
		target.is_exit = true
		target.dragon_cleared = false
		target.monster_health = 1
		Game.character.has_ring = true
		if ranged:
			assert(Game.add_object(ObjectCatalog.Objects.FLYING_DAGGERS))
			assert(ui.world.selection.select_cell(target.grid_position))
			assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FLYING_DAGGERS))
			_helper._deliver(ui.player_dice_tray, [1, 1])
		else:
			assert(player.move_to_adjacent(Vector2i.UP))
			player._process(10.0)
			Game.character.base_bonus = 100
			player.combat.resolve_round([6, 6], [1, 1])
		assert(player.combat.health == 41 and target.dragon_cleared)
		assert(not player.resolve_monster_defeat(target) and player.combat.health == 41)
		assert(SHIELD in Game.character.equipment.values())
		await _dispose(ui)


func test_lethal_bow_restoring_shield_does_not_grant_shield_heal_but_fangs_still_work() -> void:
	for fangs: bool in [false, true]:
		var ui: DungeonUi = _fixture(true, fangs)
		var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 3)
		target.monster_health = 1
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		assert(SHIELD not in Game.character.equipment.values())
		_helper._deliver(ui.player_dice_tray, [1])
		assert(SHIELD in Game.character.equipment.values() and Game.character.armor == 2)
		assert(ui.world.player.combat.health == (41 if fangs else 40))
		assert(target.treasures_remaining == 2 and ui.world.player.chest_roll_pending)
		assert(not ui.world.player.resolve_monster_defeat(target))
		await _dispose(ui)


func test_lethal_first_melee_round_with_borrowed_bow_does_not_heal_after_restore() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	target.monster_health = 2
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	await _helper._finish_approach(ui)
	assert(ui.world.player.combat.round_pending and SHIELD not in Game.character.equipment.values())
	_helper._deliver(ui.player_dice_tray, [6, 6])
	_helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(SHIELD in Game.character.equipment.values())
	assert(ui.world.player.combat.health == 40)
	assert(not ui.world.player.combat.shield_active_on_victory)
	await _dispose(ui)


func test_environmental_monster_death_heals_only_if_shield_is_still_equipped() -> void:
	for bow: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var hazard: Cell = player.level.cells[player.grid_position + Vector2i.UP * 2]
		hazard.room_content = RoomCatalog.RoomContent.GAS_HAZARD
		var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP * 3)
		target.monster_health = 2 if bow else 3
		var weapon: int = ObjectCatalog.Objects.BOW
		var faces: Array[int] = [1]
		if not bow:
			weapon = ObjectCatalog.Objects.FLYING_DAGGERS
			faces = [1, 1]
			assert(Game.add_object(weapon))
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_use(weapon))
		_helper._deliver(ui.player_dice_tray, faces)
		for attempt: int in range(100):
			if not ui.world.ranged_attack.traversal.busy:
				break
			await get_tree().create_timer(0.01).timeout
		assert(not ui.world.ranged_attack.traversal.busy and hazard.get_encounter() == null)
		assert(player.combat.health == (40 if bow else 41))
		assert(SHIELD in Game.character.equipment.values())
		await _dispose(ui)


func test_wounding_escape_and_environment_damage_do_not_heal_or_resurrect() -> void:
	var ui: DungeonUi = _fixture()
	_melee(ui, 12)
	ui.world.player.combat.resolve_round([6, 6], [1, 1])
	assert(ui.world.player.combat.active and ui.world.player.combat.health == 40)
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.health == 39)
	ui.world.player.combat.apply_environment_damage(1, "Daño ambiental")
	assert(ui.world.player.combat.health == 38)
	ui.world.player.combat.apply_environment_damage(100, "Daño mortal")
	assert(ui.world.player.is_dead and SHIELD in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
