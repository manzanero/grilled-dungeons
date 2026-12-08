class_name VampireFangsTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const FANGS = ObjectCatalog.Objects.VAMPIRE_FANGS
var _helper: RangedAttackTest


func _fixture(with_fangs: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.health = 40
	if with_fangs:
		assert(Game.add_object(FANGS))
	return ui


func test_melee_heals_before_loot_without_equipping_or_consuming_and_only_once() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	target.monster_health = 1
	var equipment: Dictionary = Game.character.equipment.duplicate()
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	player.combat.resolve_round([6, 6], [1, 1])
	assert(player.combat.health == 41 and target.get_encounter() == null)
	assert(not player.chest_roll_pending and target.treasures_remaining == 2)
	assert(FANGS in Game.character.inventory and Game.character.equipment == equipment)
	assert(ui.player_hud.current_health_label.text == "41")
	player._on_combat_finished("victory")
	assert(not player.resolve_monster_defeat(target))
	assert(player.combat.health == 41 and ui.world.level.metadata.monsters[7].killed == 1)
	await _dispose(ui)


func test_ranged_kill_heals_once_before_remote_treasure_roll() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 3)
	target.monster_health = 1
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.combat.health == 41 and target.treasures_remaining == 2)
	assert(ui.world.player.chest_roll_pending and not ui.world.player.combat.active)
	assert(ui.world.player.ranged_loot_cell == target)
	_helper._deliver(ui.player_dice_tray, [6]) # Late impact cannot heal or consume loot.
	ui.world.ranged_attack._resolve_lethal_hit(target, MonsterCatalog.get_by_index(1))
	assert(ui.world.player.combat.health == 41 and target.treasures_remaining == 2)
	assert(ui.world.level.metadata.monsters[7].killed == 1)
	await _dispose(ui)


func test_all_environmental_deaths_during_approach_heal_without_melee() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.VINES, RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD, RoomCatalog.RoomContent.PIT]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var hazard: Cell = player.level.cells[player.grid_position + Vector2i.UP * 2]
		hazard.room_content = content
		var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP * 3)
		target.monster_health = 2
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		_helper._deliver(ui.player_dice_tray, [1])
		if RoomCatalog.requires_environment_roll(content):
			for attempt: int in range(100):
				if ui.world.ranged_attack.traversal._rolling:
					break
				await get_tree().create_timer(0.01).timeout
			assert(ui.world.ranged_attack.traversal._rolling)
			_helper._deliver(ui.enemy_dice_tray, [1])
		for attempt: int in range(100):
			if not ui.world.ranged_attack.traversal.busy:
				break
			await get_tree().create_timer(0.01).timeout
		assert(not ui.world.ranged_attack.traversal.busy)
		assert(player.combat.health == 41 and not player.combat.active)
		assert(hazard.get_encounter() == null and hazard.treasures_remaining == 2)
		assert(hazard.room_content == content and FANGS in Game.character.inventory)
		assert(ui.world.level.metadata.monsters[7].killed == 1)
		await _dispose(ui)


func test_unmoved_dragon_counts_in_both_melee_and_ranged_paths() -> void:
	for ranged: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var target: Cell = player.level.cells[player.grid_position + Vector2i.UP]
		target.is_exit = true
		target.dragon_cleared = false
		target.monster_health = 1
		Game.character.has_ring = true
		if ranged:
			assert(ui.world.selection.select_cell(target.grid_position))
			assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
			_helper._deliver(ui.player_dice_tray, [1])
		else:
			assert(player.move_to_adjacent(Vector2i.UP))
			player._process(10.0)
			Game.character.base_bonus = 100
			player.combat.resolve_round([6, 6], [1, 1])
		assert(player.combat.health == 41 and target.dragon_cleared)
		assert(not player.resolve_monster_defeat(target) and player.combat.health == 41)
		await _dispose(ui)


func test_cap_and_repeated_new_monsters_in_same_room_do_not_block_future_rewards() -> void:
	var ui: DungeonUi = _fixture()
	var coordinates: Vector2i = ui.world.player.grid_position + Vector2i.UP
	for index: int in range(3):
		var target: Cell = _helper._monster(ui, coordinates)
		assert(ui.world.player.resolve_monster_defeat(target))
		assert(ui.world.player.combat.health == 41 + index)
		assert(not ui.world.player.resolve_monster_defeat(target))
	Game.character.health = 98
	var target: Cell = _helper._monster(ui, coordinates)
	assert(ui.world.player.resolve_monster_defeat(target))
	assert(ui.world.player.combat.health == 99)
	target = _helper._monster(ui, coordinates)
	assert(ui.world.player.resolve_monster_defeat(target))
	assert(ui.world.player.combat.health == 99 and FANGS in Game.character.inventory)
	await _dispose(ui)


func test_no_item_no_healing_and_acquiring_after_death_is_not_retroactive() -> void:
	var ui: DungeonUi = _fixture(false)
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.resolve_monster_defeat(target))
	assert(ui.world.player.combat.health == 40)
	assert(Game.add_object(FANGS))
	assert(not ui.world.player.resolve_monster_defeat(target))
	assert(ui.world.player.combat.health == 40)
	await _dispose(ui)


func test_wounding_escape_damage_and_death_never_activate_fangs() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_helper._monster(ui, player.grid_position + Vector2i.UP)
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	# A noncritical hit wounds without killing, so the passive must not heal yet.
	player.combat.resolve_round([4, 5], [1, 1])
	assert(player.combat.active and player.combat.health == 40)
	player.combat.escape()
	assert(player.combat.health == 39)
	player.combat.apply_environment_damage(1, "Daño ambiental")
	assert(player.combat.health == 38)
	player.combat.apply_environment_damage(100, "Daño mortal")
	assert(player.is_dead and FANGS in Game.character.inventory)
	await _dispose(ui)


func test_each_short_click_rejects_passive_activation_with_error_sound_without_mutation() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	assert(card.object_index == FANGS)
	var inventory: Array = Game.character.inventory.duplicate()
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var logger: Log = ui.get_node("Log") as Log
	for attempt: int in range(3):
		logger.error_sound.stop()
		var count: int = ui.logs_container.get_child_count()
		card._on_hold_started()
		card._on_activation_button_pressed()
		assert(logger.error_sound.playing)
		assert(logger.error_sound.stream.resource_path == "res://resources/sounds/error.mp3")
		assert(ui.logs_container.get_child_count() == count + 1)
		assert((ui.logs_container.get_child(count) as RichTextLabel).get_parsed_text().contains("efecto pasivo"))
		assert(not card.activated and not ui.player_dice_tray.busy)
		assert(Game.character.inventory == inventory and Game.character.equipment == equipment)
		assert(ui.world.player.combat.health == 40)
	await _dispose(ui)


func test_long_press_only_inspects_silently_and_floor_card_still_picks_up() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	var logger: Log = ui.get_node("Log") as Log
	logger.error_sound.stop()
	var count: int = ui.logs_container.get_child_count()
	card._on_hold_started()
	card._on_hold_timeout()
	card._on_activation_button_pressed()
	assert(ui.player_hud.object_details.visible and not logger.error_sound.playing)
	assert(ui.logs_container.get_child_count() == count and not card.activated)
	assert(ui.world.player.combat.health == 40 and FANGS in Game.character.inventory)
	await _dispose(ui)
	ui = _fixture(false)
	ui.world.player.current_cell.room_inventory = [FANGS]
	ui.world.player.room_inventory_changed.emit(ui.world.player.current_cell)
	var floor_card: ObjectCard = ui.room_hud._room_cards[0]
	floor_card._on_hold_started()
	floor_card._on_activation_button_pressed()
	assert(FANGS in Game.character.inventory and ui.world.player.current_cell.room_inventory.is_empty())
	assert(not (ui.get_node("Log") as Log).error_sound.playing and ui.world.player.combat.health == 40)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
