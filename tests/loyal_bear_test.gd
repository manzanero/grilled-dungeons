class_name LoyalBearTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const BEAR = ObjectCatalog.Objects.LOYAL_BEAR
var _helper: RangedAttackTest


func _fixture(owned: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player.combat.health = 40
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	if owned:
		assert(Game.add_object(BEAR))
	return ui


func _begin(ui: DungeonUi) -> void:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 99, 2, 4, MonsterCatalog.get_by_index(1).texture_path)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active)


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	ui.world.player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func _fill_inventory() -> void:
	for index: int in ObjectCatalog.object_data:
		if Game.character.inventory.size() >= Game.INVENTORY_CAPACITY:
			break
		if index != BEAR and not Game.has_object(index):
			assert(Game.add_object(index))
	assert(Game.character.inventory.size() == 8)


func test_unique_companion_card_is_passive_inspectable_and_discardable_with_full_inventory_and_room() -> void:
	var ui: DungeonUi = _fixture(false)
	assert(not ui.player_hud.bears_card.visible)
	_fill_inventory()
	var inventory: Array = Game.character.inventory.duplicate()
	var equipment: Dictionary = Game.character.equipment.duplicate()
	assert(Game.add_object(BEAR))
	assert(Game.has_object(BEAR) and BEAR not in Game.character.inventory)
	assert(Game.character.inventory == inventory and Game.character.equipment == equipment)
	assert(not Game.add_object(BEAR) and not Game.equip_object(BEAR))
	assert(ui.world.player.combat.player_dice_count == 3 and Game.character.bonus == 0)
	var card: ObjectCard = ui.player_hud.bears_card
	assert(card.visible and card.object_index == BEAR and card.inspection_only)
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(not card.activated and not card.activation_button.button_pressed)
	card._on_hold_started()
	card._on_hold_timeout()
	assert(ui.player_hud.object_details.visible and ui.player_hud.object_details.object_index == BEAR)
	await get_tree().create_timer(0.04).timeout
	assert(ui.player_hud.object_details.close_button.get_global_rect().end.y <= float(ui.player_hud.object_details.size.y))
	assert(ui.player_hud.object_details.discard_button.get_global_rect().end.y <= float(ui.player_hud.object_details.size.y))
	ui.world.player.current_cell.room_inventory.assign([0, 1, 2, 3])
	assert(ui.world.player.can_drop_object(BEAR))
	ui.player_hud.object_details._discard_object()
	assert(not Game.has_object(BEAR) and not card.visible and not ui.player_hud.object_details.visible)
	assert(ui.world.player.current_cell.room_inventory == [0, 1, 2, 3])
	assert(Game.character.inventory == inventory and ui.world.player.combat.player_dice_count == 2)
	assert(not Game.release_bear())
	await _dispose(ui)


func test_room_pickup_works_with_full_inventory_and_remote_inspection_cannot_acquire_bear() -> void:
	var ui: DungeonUi = _fixture(false)
	_fill_inventory()
	var target: Cell = ui.world.player.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.room_inventory.append(BEAR)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.room_hud._room_cards[0].activation_button.disabled)
	ui.room_hud._room_cards[0]._on_activation_button_pressed()
	assert(not Game.has_object(BEAR) and BEAR in target.room_inventory)
	ui.world.selection.clear()
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.pick_up_room_object(BEAR))
	assert(Game.has_object(BEAR) and Game.character.inventory.size() == 8 and target.room_inventory.is_empty())
	target.room_inventory.append(BEAR)
	assert(not ui.world.player.pick_up_room_object(BEAR))
	assert(target.room_inventory == [BEAR] and Game.has_object(BEAR))
	await _dispose(ui)


func test_bear_treasure_drops_normally_and_owned_or_cached_duplicates_use_next_item() -> void:
	var ui: DungeonUi = _fixture(false)
	var cell: Cell = ui.world.player.current_cell
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(ui.world.player.open_chest())
	_helper._deliver(ui.player_dice_tray, [6, 4])
	assert(cell.room_inventory == [BEAR] and not Game.has_object(BEAR))
	assert(ui.world.player.pick_up_room_object(BEAR))
	for cached: bool in [false, true]:
		cell.room_content = RoomCatalog.RoomContent.TREASSURE
		cell.chest_object_index = BEAR if cached else -1
		assert(ui.world.player.open_chest())
		if not cached:
			assert(ui.player_dice_tray.busy)
			_helper._deliver(ui.player_dice_tray, [6, 4])
		assert(not ui.player_dice_tray.busy)
		assert(not ui.world.player.chest_roll_pending and cell.room_inventory == [ObjectCatalog.Objects.GREAT_STEEL_AXE])
		cell.room_inventory.clear()
	assert(Game.has_object(BEAR) and BEAR not in Game.character.inventory)
	await _dispose(ui)


func test_bear_adds_real_third_die_strength_adds_fourth_and_losing_round_does_not_dismiss() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	_round(ui, [1, 2, 3], [6, 6])
	assert(combat.last_round.player_total == 6 and combat.health == 30 and Game.has_object(BEAR))
	assert(combat.player_dice_count == 3 and ui.player_dice_tray._count == 3)
	assert(Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION))
	assert(ui.world.player.drink_strength_potion())
	_round(ui, [1, 2, 3, 4], [1, 1])
	assert(combat.last_round.player_total == 10 and combat.last_round.player_bonus == 0)
	assert(combat.player_dice_count == 4 and ui.player_dice_tray._count == 4)
	assert(Game.has_object(BEAR) and ui.player_hud.bears_card.visible)
	combat.enemy_health = 1
	_round(ui, [6, 6, 6, 6], [1, 1])
	assert(combat.outcome == "victory" and Game.has_object(BEAR))
	assert(combat.player_dice_count == 3)
	await _dispose(ui)


func test_four_dice_protections_preserve_bear_and_all_unrelated_dice() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.STRENGTH_POTION, ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]:
		assert(Game.add_object(index))
	_begin(ui)
	assert(ui.world.player.drink_strength_potion())
	_round(ui, [1, 2, 3, 4], [6, 6])
	assert(ui.damage_choice.dialog_text.contains("Perderás 6 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.player_dice_tray, [6, 2, 3, 4])
	await get_tree().create_timer(0.04).timeout
	assert(ui.damage_choice.dialog_text.contains("Perderás 1 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.enemy_dice_tray, [6, 6])
	await get_tree().create_timer(0.04).timeout
	ui.damage_choice.choose(ObjectCatalog.Objects.DRAGON_SONG)
	await get_tree().create_timer(0.04).timeout
	assert(ui.world.player.combat.last_round.player_dice == [6, 2, 3, 4])
	assert(ui.world.player.combat.last_round.prevented_damage == 1 and Game.has_object(BEAR))
	assert(ui.world.player.combat.health == 40)
	await _dispose(ui)


func test_death_always_dismisses_before_sandals_rescue_in_combat_and_environment() -> void:
	for sandals: bool in [false, true]:
		for cause: String in ["combat", "damage", "pit"]:
			var ui: DungeonUi = _fixture()
			var player: Player = ui.world.player
			if sandals:
				assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
				assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			if cause == "combat":
				_begin(ui)
			player.combat.health = 1
			var rescue_bears: Array[bool] = []
			player.sandals_activated.connect(func() -> void: rescue_bears.append(Game.has_object(BEAR)))
			if cause == "combat":
				player.combat.resolve_round([1, 1, 1], [6, 6])
			else:
				player.combat.apply_environment_damage(100, "Prueba de muerte", cause == "pit")
			assert(not Game.has_object(BEAR) and not ui.player_hud.bears_card.visible)
			assert(player.combat.player_dice_count == 2)
			if sandals:
				assert(player.combat.outcome == "rescued" and player.combat.health == 1)
				assert(rescue_bears == [false])
			else:
				assert(player.is_dead)
			await _dispose(ui)


func test_completion_dismisses_once_without_touching_inventory() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	ui.world.player.dungeon_completed.disconnect(ui._on_dungeon_completed)
	ui.world.player.dungeon_completed.emit()
	assert(not Game.has_object(BEAR) and not ui.player_hud.bears_card.visible)
	assert(Game.character.inventory == inventory)
	var count: int = ui.logs_container.get_child_count()
	ui.world.player.dungeon_completed.emit()
	assert(ui.logs_container.get_child_count() == count)
	await _dispose(ui)


func test_retreat_always_confirms_cancel_changes_nothing_then_confirm_uses_bear_or_one_health() -> void:
	for owned: bool in [false, true]:
		var ui: DungeonUi = _fixture(owned)
		_begin(ui)
		var player: Player = ui.world.player
		player.combat.enemy_health = 10
		var position: Vector3 = player.global_position
		assert(not player.move_to_adjacent(Vector2i.DOWN))
		assert(player.escape_confirmation_pending and ui.escape_confirmation.visible and get_tree().paused)
		assert(player.combat.health == 40 and player.combat.enemy_health == 10 and Game.has_object(BEAR) == owned)
		assert(not Game.can_change_equipment() and not player.drop_object(BEAR))
		assert(ui.player_hud.bears_card.activation_locked)
		if owned:
			assert(ui.escape_confirmation.dialog_text.contains("no perderás salud") and ui.escape_confirmation.dialog_text.contains("se marchará"))
		else:
			assert(ui.escape_confirmation.dialog_text.contains("Perderás 1 de salud"))
		ui.escape_confirmation.canceled.emit()
		assert(not get_tree().paused and not player.escape_confirmation_pending and not ui.escape_confirmation.visible)
		assert(player.combat.active and player.global_position == position and player.combat.health == 40)
		assert(Game.has_object(BEAR) == owned and player.combat.enemy_health == 10)
		assert(player.request_escape())
		ui.escape_confirmation.confirmed.emit()
		assert(not get_tree().paused and not player.escape_confirmation_pending)
		assert(player.combat.outcome == "escape" and player.combat.health == (40 if owned else 39))
		assert(ui.player_hud.current_health_label.text == str(player.combat.health))
		assert(player.combat.enemy_health == 99 and not Game.has_object(BEAR))
		ui.escape_confirmation.confirmed.emit()
		assert(player.combat.health == (40 if owned else 39))
		await _dispose(ui)


func test_lethal_escape_warning_and_bear_protection_preserve_sandals() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture(mode == 2)
		if mode != 0:
			assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		_begin(ui)
		ui.world.player.combat.health = 1
		assert(ui.world.player.request_escape())
		assert(ui.escape_confirmation.dialog_text.contains("mortal") == (mode != 2))
		if mode == 1:
			assert(ui.escape_confirmation.dialog_text.contains("sandalias"))
		ui.escape_confirmation.confirmed.emit()
		if mode == 0:
			assert(ui.world.player.is_dead)
		elif mode == 1:
			assert(ui.world.player.combat.outcome == "rescued" and ui.world.player.combat.health == 1)
		else:
			assert(ui.world.player.combat.outcome == "escape" and ui.world.player.combat.health == 1)
			assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
		await _dispose(ui)


func test_pending_actions_never_offer_escape_or_discard_bear() -> void:
	for mode: int in range(15):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var player: Player = ui.world.player
		match mode:
			0: player.is_moving = true
			1: player._approaching_encounter = true
			2: player.monster_travel_pending = true
			3: player.trap_roll_pending = true
			4: player.chest_roll_pending = true
			5: player.ranged_roll_pending = true
			6: player.is_building = true
			7: player.is_drawing_room = true
			8: player.is_completed = true
			9: player.combat.health = 0
			10: get_tree().paused = true
			11: assert(ui.player_dice_tray.request_roll(3))
			12: assert(ui.enemy_dice_tray.request_roll(2))
			13: player.combat.healing_roll_pending = true
			14: player.combat.fight_round()
		assert(not player.request_escape() and not player.drop_object(BEAR))
		assert(Game.has_object(BEAR) and not ui.escape_confirmation.visible)
		get_tree().paused = false
		await _dispose(ui)


func test_stale_health_bear_or_encounter_changes_cancel_confirmation_without_escape() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var player: Player = ui.world.player
		assert(player.request_escape())
		assert(not player.request_escape())
		match mode:
			0: player.combat.health = 39
			1: Game.release_bear()
			2:
				player.combat.active = false
				player.combat.begin(player.combat.enemy)
		ui.escape_confirmation.confirmed.emit()
		assert(not get_tree().paused and not player.escape_confirmation_pending)
		assert(player.combat.active and player.combat.health == (39 if mode == 0 else 40))
		assert(Game.has_object(BEAR) == (mode != 1))
		await _dispose(ui)


func test_external_pause_is_not_owned_and_scene_teardown_releases_owned_pause() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	get_tree().paused = true
	assert(not ui.world.player.request_escape())
	ui.escape_confirmation.cancel()
	assert(get_tree().paused)
	get_tree().paused = false
	assert(ui.world.player.request_escape())
	ui.escape_confirmation.free()
	assert(not get_tree().paused and not ui.world.player.escape_confirmation_pending)
	assert(ui.world.player.combat.active and Game.has_object(BEAR))
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
