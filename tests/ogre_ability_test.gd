class_name OgreAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Ogro", 7, 1)
	Game.character.health = 99
	Game.character.max_health = 99
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	return ui


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(100.0)
	return target


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func _spells() -> Array[int]:
	var spells: Array[int] = []
	for index: int in ObjectCatalog.object_data:
		if ObjectCatalog.get_object_by_index(index).is_magic:
			spells.append(index)
	return spells


func test_only_ogre_has_one_base_armor_and_only_catalog_spells_are_restricted() -> void:
	for difficulty: int in range(3):
		for archetype: int in range(Game.ARCHETYPES.size()):
			Game.create_character("Prueba", archetype, difficulty)
			assert(Game.total_armor() == (1 if archetype == 7 else 0))
			for index: int in ObjectCatalog.object_data:
				var blocked: bool = archetype == 7 and ObjectCatalog.get_object_by_index(index).is_magic
				assert(Game.spell_rejection_reason(index).is_empty() == not blocked)
			for refresh: int in range(3):
				Game.refresh_stats()
				assert(Game.total_armor() == (1 if archetype == 7 else 0))
			assert(Game.character.armor == 0)


func test_base_armor_stacks_with_equipment_and_refresh_unequip_and_restart_never_duplicate_it() -> void:
	var ui: DungeonUi = _fixture()
	assert(ui.player_hud.armor_label.text == "1")
	for item: int in [ObjectCatalog.Objects.MAGIC_ARMOR, ObjectCatalog.Objects.MAGIC_SHIELD]:
		assert(Game.add_object(item) and Game.equip_object(item))
	assert(Game.total_armor() == 5 and Game.character.armor == 4)
	for refresh: int in range(5):
		Game.refresh_stats()
		ui.player_hud._refresh()
		assert(Game.total_armor() == 5 and ui.player_hud.armor_label.text == "5")
	assert(Game.unequip_object(ObjectCatalog.Objects.MAGIC_ARMOR))
	assert(Game.total_armor() == 3)
	assert(Game.unequip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(Game.total_armor() == 1 and ui.player_hud.armor_label.text == "1")
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD.instantiate() as World
	get_tree().root.add_child(world)
	Game.refresh_stats()
	assert(Game.total_armor() == 1 and Game.character.base_armor == 1)
	world.free()
	await _dispose(ui)


func test_physical_round_projection_history_health_and_hud_use_same_armor() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	for with_equipment: bool in [false, true]:
		if with_equipment:
			assert(Game.add_object(ObjectCatalog.Objects.STEEL_ARMOR) and Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
			assert(Game.add_object(ObjectCatalog.Objects.STEEL_SHIELD) and Game.equip_object(ObjectCatalog.Objects.STEEL_SHIELD))
		var before: int = ui.world.player.combat.health
		var protection: int = 4 if with_equipment else 1
		assert(ui.world.player.combat.projected_damage_to_player([1, 2], [6, 6]) == 9 - protection)
		ui.world.player.combat.fight_round()
		helper._deliver(ui.player_dice_tray, [1, 2])
		helper._deliver(ui.enemy_dice_tray, [6, 6])
		assert(ui.world.player.combat.health == before - (9 - protection))
		assert(ui.world.player.combat.last_round.protection == protection)
		assert(ui.world.player.combat.last_round.damage_to_player == 9 - protection)
		assert(ui.player_hud.armor_label.text == str(protection))
	assert(Game.character.base_armor == 1)
	await _dispose(ui)


func test_one_point_of_passive_armor_prevents_damage_and_unnecessary_protection_prompt() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	_begin(ui)
	assert(ui.world.player.combat.projected_damage_to_player([2, 3], [3, 3]) == 0)
	ui.world.player.combat.fight_round()
	helper._deliver(ui.player_dice_tray, [2, 3])
	helper._deliver(ui.enemy_dice_tray, [3, 3])
	assert(not ui.damage_choice.pending and ui.world.player.combat.round_number == 1)
	assert(ui.world.player.combat.health == 99 and not ui.world.player.combat.luck_used)
	assert(ui.world.health_feedback.active.is_empty())
	await _dispose(ui)


func test_environment_damage_still_bypasses_passive_and_equipped_armor() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_ARMOR) and Game.equip_object(ObjectCatalog.Objects.MAGIC_ARMOR))
	ui.world.player.combat.apply_environment_damage(3, "Trampa de prueba")
	assert(ui.world.player.combat.health == 96 and Game.total_armor() == 3)
	await _dispose(ui)


func test_all_spell_cards_reject_without_consuming_equipping_or_starting_dice() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.selection.select_cell(target.grid_position))
	for index: int in _spells():
		assert(Game.add_object(index))
		var inventory: Array = Game.character.inventory.duplicate()
		var card: ObjectCard = ui.player_hud._inventory_cards[Game.character.inventory.find(index)]
		card._on_hold_started()
		card._on_activation_button_pressed()
		assert(not card.activated and not ui.player_dice_tray.busy and not ui.world.player.ranged_roll_pending)
		assert(Game.character.inventory == inventory and Game.character.equipment.is_empty())
		assert(not Game.equip_object(index, true))
		assert((ui.get_node("Log") as Log).error_sound.playing)
	assert(Game.total_armor() == 1 and target.get_encounter_health() == 12)
	await _dispose(ui)


func test_ranged_spell_backends_reject_outside_and_at_start_of_combat() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.selection.select_cell(target.grid_position))
	for item: int in [ObjectCatalog.Objects.FIRE_BALL, ObjectCatalog.Objects.MAGIC_VINE, ObjectCatalog.Objects.FLYING_DAGGERS]:
		assert(Game.add_object(item))
	for opening: bool in [false, true]:
		if opening:
			assert(ui.world.player.move_to_adjacent(Vector2i.UP))
			ui.world.player._process(100.0)
		for item: int in [ObjectCatalog.Objects.FIRE_BALL, ObjectCatalog.Objects.MAGIC_VINE, ObjectCatalog.Objects.FLYING_DAGGERS]:
			assert(not ui.world.ranged_attack.can_use(item, target))
			assert(not ui.world.ranged_attack.try_use(item))
			assert(Game.has_object(item))
		assert(not ui.world.player.combat.opening_shot_used and not ui.world.player.combat.round_pending)
		assert(not ui.player_dice_tray.busy and target.get_encounter_health() == 12)
	await _dispose(ui)


func test_magic_map_and_teleport_direct_backends_do_not_modify_room_or_move_ogre() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.is_revealed = false
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_MAP))
	assert(Game.add_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL))
	var position: Vector3 = ui.world.player.global_position
	assert(not ui.world.selection.use_magic_map())
	assert(not ui.world.player.use_teleport_crystal(target))
	assert(ui.world.player.global_position == position and not target.is_revealed)
	assert(Game.has_object(ObjectCatalog.Objects.MAGIC_MAP) and Game.has_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL))
	await _dispose(ui)


func test_witch_and_song_are_not_offered_but_pendant_remains_usable() -> void:
	var ui: DungeonUi = _fixture()
	for item: int in [ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG, ObjectCatalog.Objects.LUCK_PENDAT]:
		assert(Game.add_object(item))
	_begin(ui)
	var logs: int = ui.logs_container.get_child_count()
	assert(not ui.combat_dice_sequence.witch.offer([6, 6], 8, Callable()))
	assert(ui.logs_container.get_child_count() == logs)
	ui.world.player.combat.fight_round()
	helper._deliver(ui.player_dice_tray, [1, 2])
	helper._deliver(ui.enemy_dice_tray, [6, 6])
	assert(ui.damage_choice.options == [ObjectCatalog.Objects.LUCK_PENDAT])
	assert(ui.damage_choice.dialog_text.contains("Perderás 8 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	ui.damage_choice.choose(ObjectCatalog.Objects.DRAGON_SONG)
	assert(ui.world.player.combat.round_number == 0)
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.04).timeout
	helper._deliver(ui.player_dice_tray, [6, 2])
	await get_tree().create_timer(0.04).timeout
	assert(ui.world.player.combat.health == 96 and ui.world.player.combat.luck_used)
	assert(Game.has_object(ObjectCatalog.Objects.WITCH_DICE) and Game.has_object(ObjectCatalog.Objects.DRAGON_SONG))
	assert(ui.world.player.combat.last_round.protection == 1)
	await _dispose(ui)


func test_spell_inspection_and_drop_are_allowed_without_casting_or_consumption() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.FIRE_BALL))
	var card: ObjectCard = ui.player_hud._inventory_cards[0]
	card._on_hold_started()
	card._on_hold_timeout()
	assert(ui.player_hud.object_details.visible and Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	ui.player_hud.object_details.close_details()
	assert(ui.world.player.drop_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(not Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(ObjectCatalog.Objects.FIRE_BALL in ui.world.player.current_cell.room_inventory)
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(Game.has_object(ObjectCatalog.Objects.FIRE_BALL) and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_nonspell_ranged_attack_and_health_potion_are_allowed() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
	ui.world.player.combat.health = 40
	assert(ui.world.player.health_potion.try_use())
	helper._deliver(ui.player_dice_tray, [2, 3])
	assert(ui.world.player.combat.health == 45)
	assert(Game.add_object(ObjectCatalog.Objects.BOW))
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	helper._deliver(ui.player_dice_tray, [3])
	assert(target.monster_health == 9 and Game.total_armor() == 1)
	await _dispose(ui)


func test_passive_portrait_rejects_with_sound_and_long_press_only_explains() -> void:
	var ui: DungeonUi = _fixture()
	var before: Dictionary = Game.character.duplicate(true)
	ui.player_hud._on_character_pressed()
	assert((ui.get_node("Log") as Log).error_sound.playing and Game.character == before)
	(ui.get_node("Log") as Log).error_sound.stop()
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible and Game.character == before)
	assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
	assert(not (ui.get_node("Log") as Log).error_sound.playing and not ui.player_dice_tray.busy)
	await _dispose(ui)
