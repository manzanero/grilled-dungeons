class_name EquipmentActionLockTest
extends Node

const RANGED_TEST = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = RANGED_TEST.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	Game.add_object(ObjectCatalog.Objects.STEEL_ARMOR)
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	return ui


func _assert_blocked(ui: DungeonUi) -> void:
	var equipment_before: Dictionary = Game.character.equipment.duplicate()
	var inventory_before: Array = Game.character.inventory.duplicate()
	var bonus_before: int = Game.character.bonus
	var armor_before: int = Game.character.armor
	var log_count: int = ui.logs_container.get_child_count()
	assert(not ui.world.player.can_change_equipment() and not Game.can_change_equipment())
	var equipped_draw_mode: BaseButton.DrawMode = ui.player_hud._inventory_cards[1].activation_button.get_draw_mode()
	ui.player_hud._process(0.0)
	for card: ObjectCard in ui.player_hud._inventory_cards:
		assert(card.activation_locked and not card.activation_button.disabled)
		assert(card.activation_button.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(card.activation_button.button_pressed == card.activated)
	assert(ui.player_hud._inventory_cards[1].activation_button.get_draw_mode() == equipped_draw_mode)
	assert(not Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	assert(not Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR, true))
	assert(not Game.unequip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(not ui.world.player.can_drop_object(ObjectCatalog.Objects.STING_SWORD))
	# A queued/stale UI signal must be rejected and its toggle restored too.
	ui.player_hud._inventory_cards[1].activated = false
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.STING_SWORD, false)
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.STEEL_ARMOR, true)
	assert(ui.player_hud._inventory_cards[1].activated)
	assert(Game.character.equipment == equipment_before and Game.character.inventory == inventory_before)
	assert(Game.character.bonus == bonus_before and Game.character.armor == armor_before)
	assert(ui.logs_container.get_child_count() == log_count)


func _assert_ready(ui: DungeonUi) -> void:
	assert(Game.can_change_equipment())
	ui.player_hud._process(0.0)
	for card: ObjectCard in ui.player_hud._inventory_cards:
		assert(not card.activation_locked and not card.activation_button.disabled)
		assert(card.activation_button.mouse_filter == Control.MOUSE_FILTER_STOP)


func test_movement_approach_construction_and_pending_rolls_block_equipment() -> void:
	var ui: DungeonUi = _fixture()
	var flags: Array[String] = ["is_moving", "_approaching_encounter", "is_building", "is_drawing_room", "ranged_roll_pending", "trap_roll_pending", "chest_roll_pending"]
	for flag: String in flags:
		ui.world.player.set(flag, true)
		_assert_blocked(ui)
		ui.world.player.set(flag, false)
		_assert_ready(ui)
	ui.world.player.combat.round_pending = true
	_assert_blocked(ui)
	ui.world.player.combat.round_pending = false
	_assert_ready(ui)
	await _dispose(ui)


func test_both_dice_trays_block_during_rolling_glowing_and_reading() -> void:
	var ui: DungeonUi = _fixture()
	for tray: DiceTray in [ui.player_dice_tray, ui.enemy_dice_tray]:
		for state: DiceTray.State in [DiceTray.State.ROLLING, DiceTray.State.GLOWING, DiceTray.State.HOLDING]:
			tray.state = state
			_assert_blocked(ui)
		tray.state = DiceTray.State.READY
		_assert_ready(ui)
	await _dispose(ui)


func test_pause_death_and_completion_block_equipment() -> void:
	var ui: DungeonUi = _fixture()
	get_tree().paused = true
	_assert_blocked(ui)
	get_tree().paused = false
	_assert_ready(ui)
	ui.world.player.combat.health = 0
	_assert_blocked(ui)
	ui.world.player.combat.health = 99
	ui.world.player.is_completed = true
	_assert_blocked(ui)
	ui.world.player.is_completed = false
	_assert_ready(ui)
	await _dispose(ui)


func test_between_rounds_equipment_is_allowed_at_combat_midpoint() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player.combat.active = true
	player.global_position = player.current_cell.global_position + Vector3(0, 0, 2.5)
	assert(not player.is_at_room_center())
	_assert_ready(ui)
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.STING_SWORD, false)
	assert(ObjectCatalog.Objects.STING_SWORD not in Game.character.equipment.values())
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.STEEL_ARMOR, true)
	assert(Game.character.equipment.armor == ObjectCatalog.Objects.STEEL_ARMOR)
	assert(not player.can_drop_object(ObjectCatalog.Objects.STEEL_ARMOR))
	await _dispose(ui)


func test_consumption_can_remove_equipped_items_without_unlocking_manual_changes() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.is_moving = true
	assert(not Game.unequip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(Game.remove_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ObjectCatalog.Objects.STING_SWORD not in Game.character.inventory)
	assert(ObjectCatalog.Objects.STING_SWORD not in Game.character.equipment.values())
	assert(not Game.can_change_equipment())
	await _dispose(ui)


func test_ranged_auto_equip_consumption_and_between_round_unlock() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = ui.world.level.cells[player.grid_position + Vector2i.UP * 2]
	target.is_exit = true
	target.monster = null
	target.dragon_cleared = false
	Game.add_object(ObjectCatalog.Objects.DRAGON_SPEAR)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(ObjectCatalog.Objects.DRAGON_SPEAR in Game.character.equipment.values())
	assert(not Game.can_change_equipment())
	_helper._deliver(ui.player_dice_tray, [1, 1, 1])
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.equipment.values())
	assert(not Game.can_change_equipment())
	await _helper._finish_approach(ui)
	assert(player.combat.active and player.combat.round_pending)
	assert(not Game.can_change_equipment())
	ui.combat_dice_sequence.cancel()
	assert(player.combat.active and not player.combat.round_pending)
	# An interrupted first round still owns the borrowed-hand snapshot.
	assert(player.ranged_equipment_locked and not Game.can_change_equipment())
	assert(not Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, [3, 3])
	_helper._deliver(ui.enemy_dice_tray, [1, 1, 1, 1])
	assert(player.combat.round_number == 1 and not player.ranged_equipment_locked)
	_assert_ready(ui)
	assert(Game.equip_object(ObjectCatalog.Objects.STEEL_ARMOR))
	await _dispose(ui)


func test_lock_interrupts_long_press_and_does_not_survive_scene_free() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	card._on_hold_started()
	assert(card._holding)
	ui.world.player.is_moving = true
	ui.player_hud._process(0.0)
	assert(card.activation_locked and not card.activation_button.disabled and not card._holding)
	assert(card.activation_button.button_pressed == card.activated)
	await _dispose(ui)
	assert(Game.can_change_equipment())


func test_logical_lock_keeps_equipped_draw_mode_and_rejects_card_clicks() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	var draw_mode: BaseButton.DrawMode = card.activation_button.get_draw_mode()
	var before: Dictionary = Game.character.equipment.duplicate()
	var events: Array[int] = [0]
	card.equipped.connect(func(_index: int, _equipped: bool) -> void: events[0] += 1)
	for cycle: int in range(4):
		ui.world.player.is_moving = true
		ui.player_hud._process(0.0)
		card._on_hold_started()
		card._on_activation_button_pressed()
		await get_tree().process_frame
		assert(card.activated and card.activation_button.button_pressed)
		assert(not card.activation_button.disabled and card.activation_locked)
		assert(card.activation_button.get_draw_mode() == draw_mode)
		assert(events[0] == 0 and Game.character.equipment == before)
		ui.world.player.is_moving = false
		ui.player_hud._process(0.0)
		assert(card.activation_button.get_draw_mode() == draw_mode)
	# A genuinely new click works after the action stops.
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(events[0] == 1 and not card.activated)
	assert(ObjectCatalog.Objects.STING_SWORD not in Game.character.equipment.values())
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
