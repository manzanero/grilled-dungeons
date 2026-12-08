class_name MagicRingTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const RING = ObjectCatalog.Objects.RING
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.max_health = 10
	ui.world.player.combat.health = 8
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	Game.events.stats_changed.emit()
	return ui


func _arrive(ui: DungeonUi) -> Cell:
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.has_ring = true
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.magic_ring.pending and ui.world.player.ring_roll_pending)
	assert(Game.character.has_ring and not target.has_ring)
	return target


func _grant(ui: DungeonUi, face: int) -> void:
	_helper._deliver(ui.player_dice_tray, [face])
	ui.world.player.magic_ring._process(0.0)


func test_all_six_faces_increase_current_and_maximum_equally_once_and_refresh_bar() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		var rolls: Array[int] = [0]
		ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
		Game.character.base_bonus = 20
		var target: Cell = _arrive(ui)
		assert(ui.player_dice_tray._count == 1 and ui.player_dice_tray._result_bonuses.is_empty())
		_grant(ui, face)
		assert(Game.character.max_health == 10 + face and ui.world.player.combat.health == 8 + face)
		assert(int(Game.character.max_health) - ui.world.player.combat.health == 2)
		assert(Game.character.ring_health_bonus == face and not ui.world.player.ring_roll_pending)
		assert(ui.player_hud.health_bar.max_value == 10 + face and ui.player_hud.health_bar.value == 8 + face)
		assert(ui.player_hud.current_health_label.text == str(8 + face) and ui.player_hud.max_health_label.text == str(10 + face))
		_helper._deliver(ui.player_dice_tray, [6])
		assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
		ui.world.player._process(10.0)
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		assert(ui.world.player.current_cell == target and rolls[0] == 1)
		assert(ui.world.player.combat.health == 8 + face and Game.character.max_health == 10 + face)
		await _helper._dispose(ui)


func test_full_inventory_passive_card_inspection_no_discard_or_equipment() -> void:
	var ui: DungeonUi = _fixture()
	for item: int in [ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.FURY_POTION, ObjectCatalog.Objects.DRAGON_SONG, ObjectCatalog.Objects.INVISIBILITY_CLOAK]:
		assert(Game.add_object(item))
	assert(Game.character.inventory.size() == 8)
	assert(Game.equip_object(ObjectCatalog.Objects.IRON_AXE))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	_arrive(ui)
	_grant(ui, 4)
	assert(Game.has_object(RING) and RING not in Game.character.inventory)
	assert(Game.character.inventory.size() == 8 and Game.character.equipment == equipment)
	assert(ui.player_hud.ring_card.visible and ui.player_hud.ring_card.inspection_only)
	assert(not ui.player_hud.get_node("M/V/H3/RingContainer/TextureRect").visible)
	var card: ObjectCard = ui.player_hud.ring_card
	var logger: Log = ui.get_node("Log") as Log
	var logs_before: int = ui.logs_container.get_child_count()
	assert(card.tooltip_text.is_empty() and card.activation_button.tooltip_text.is_empty())
	var inventory_card: ObjectCard = ui.player_hud._inventory_cards[0]
	assert(inventory_card.tooltip_text.is_empty() and inventory_card.activation_button.tooltip_text.is_empty())
	assert(ui.player_hud.character_button.tooltip_text.is_empty())
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(not card.activated and not ui.player_dice_tray.busy and Game.character.equipment == equipment)
	assert(logger.error_sound.playing and ui.logs_container.get_child_count() == logs_before + 1)
	assert((ui.logs_container.get_child(-1) as RichTextLabel).get_parsed_text().contains("Ya puedes combatir al dragón"))
	logger.error_sound.stop()
	card._on_hold_started()
	card._on_hold_timeout()
	card._on_activation_button_pressed()
	assert(not logger.error_sound.playing and ui.logs_container.get_child_count() == logs_before + 1)
	assert(ui.player_hud.object_details.visible and ui.player_hud.object_details.object_index == RING)
	assert(not ui.player_hud.object_details.discard_button.visible)
	ui.player_hud.object_details._discard_object()
	assert(Game.has_object(RING) and not ui.world.player.drop_object(RING))
	assert(not Game.equip_object(RING) and not Game.remove_object(RING) and not Game.add_object(RING))
	await _helper._dispose(ui)


func test_invalid_failed_and_cancelled_rolls_wait_for_direction_retry_and_ignore_late_faces() -> void:
	for mode: int in range(6):
		var ui: DungeonUi = _fixture()
		var target: Cell = _arrive(ui)
		match mode:
			0: _helper._deliver(ui.player_dice_tray, [])
			1: _helper._deliver(ui.player_dice_tray, [0])
			2: _helper._deliver(ui.player_dice_tray, [7])
			3: _helper._deliver(ui.player_dice_tray, [3, 4])
			4: ui.player_dice_tray.roll_failed.emit("prueba")
			5: ui.player_dice_tray.cancel_roll()
		assert(ui.world.player.magic_ring.pending and not ui.world.player.magic_ring._rolling)
		_helper._deliver(ui.player_dice_tray, [6])
		assert(Game.character.max_health == 10 and ui.world.player.combat.health == 8)
		assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
		assert(ui.world.player.current_cell == target and ui.world.player.magic_ring._rolling)
		_grant(ui, 3)
		assert(Game.character.max_health == 13 and ui.world.player.combat.health == 11)
		assert(not ui.world.player.magic_ring.pending)
		await _helper._dispose(ui)


func test_pending_bonus_blocks_other_actions_and_waits_through_external_pause() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(Game.add_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL))
	var target: Cell = _arrive(ui)
	target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
	assert(not ui.world.player.can_change_equipment() and not ui.world.player.can_interact_room_inventory())
	assert(not ui.world.player.health_potion.try_use())
	assert(not ui.world.player.use_teleport_crystal(ui.world.level.cells[Vector2i.ZERO]))
	assert(not Game.equip_object(ObjectCatalog.Objects.BOW))
	assert(not ui.world.player.drop_object(ObjectCatalog.Objects.BOW))
	assert(not ui.world.player.pick_up_room_object(ObjectCatalog.Objects.IRON_AXE))
	assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
	get_tree().paused = true
	ui.world.player.magic_ring.retry()
	ui.world.player.magic_ring._process(0.0)
	assert(ui.world.player.magic_ring.pending and Game.character.ring_health_bonus == 0)
	get_tree().paused = false
	_grant(ui, 6)
	assert(ui.world.player.can_change_equipment() and ui.world.player.combat.health == 14)
	await _helper._dispose(ui)


func test_ring_result_is_not_reused_by_trap_and_bonus_precedes_environment_damage() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.room_content = RoomCatalog.RoomContent.SPRING_TRAP
	_arrive(ui)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(Game.character.max_health == 11 and ui.world.player.combat.health == 9)
	assert(not ui.world.player.trap_roll_pending and ui.world.player.ring_roll_pending)
	ui.world.player.magic_ring._process(0.0)
	assert(ui.world.player.trap_roll_pending and ui.world.player._trap_rolling)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.combat.health == 8 and not ui.world.player.trap_roll_pending)
	assert(Game.character.ring_health_bonus == 1)
	await _helper._dispose(ui)


func test_teleport_arrival_rolls_ring_then_loot_without_reusing_ring_die() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL))
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i(2, -1)]
	target.has_ring = true
	target.treasures_remaining = 1
	assert(ui.world.player.use_teleport_crystal(target))
	assert(ui.world.player.ring_roll_pending and not ui.world.player.chest_roll_pending)
	_grant(ui, 5)
	assert(ui.world.player.chest_roll_pending and ui.player_dice_tray._count == 2)
	assert(Game.character.ring_health_bonus == 5 and ui.world.player.combat.health == 13)
	assert(ObjectCatalog.Objects.TELEPORT_CRYSTAL not in Game.character.inventory)
	await _helper._dispose(ui)


func test_pit_death_and_sandals_preserve_applied_ring_bonus_without_second_roll() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	var start: Cell = ui.world.player.current_cell
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.room_content = RoomCatalog.RoomContent.PIT
	_arrive(ui)
	_grant(ui, 4)
	assert(ui.world.player.trap_roll_pending)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.current_cell == start and ui.world.player.combat.health == 1)
	assert(Game.character.max_health == 14 and Game.character.ring_health_bonus == 4)
	assert(Game.has_object(RING) and ui.player_hud.ring_card.visible)
	await _helper._dispose(ui)


func test_cancelled_or_stale_scene_callbacks_cannot_grant_bonus_and_new_character_resets() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		_arrive(ui)
		if mode == 0:
			ui.world.player.magic_ring.cancel()
		elif mode == 1:
			ui.world.player.global_position.x += 1.0
		else:
			Game.character.has_ring = false
		_helper._deliver(ui.player_dice_tray, [6])
		assert(Game.character.max_health == 10 and ui.world.player.combat.health == 8)
		assert(not ui.world.player.magic_ring.pending and not ui.world.player.ring_roll_pending)
		await _helper._dispose(ui)
	Game.create_character("Nuevo", 5, 1)
	assert(not Game.character.has_ring and Game.character.ring_health_bonus == 0)
	assert(Game.character.max_health == 10 and Game.character.health == 10)


func test_full_health_grows_equally_and_health_potion_respects_new_maximum() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 10
	_arrive(ui)
	_grant(ui, 6)
	assert(Game.character.health == 16 and Game.character.max_health == 16)
	ui.world.player.combat.health = 11
	assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(ui.world.player.health_potion.try_use())
	_helper._deliver(ui.player_dice_tray, [6, 6])
	assert(Game.character.health == 16 and Game.character.max_health == 16)
	assert(Game.character.ring_health_bonus == 6)
	await _helper._dispose(ui)


func test_duplicate_ring_cell_does_not_grant_again_and_dragon_exit_unlocks() -> void:
	var ui: DungeonUi = _fixture()
	_arrive(ui)
	_grant(ui, 2)
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.has_ring = true
	target.is_exit = true
	target.monster = MonsterCatalog.get_by_index(0)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and ui.world.player.is_fighting_dragon())
	assert(Game.character.max_health == 12 and Game.character.ring_health_bonus == 2)
	assert(not ui.world.player.magic_ring.pending)
	await _helper._dispose(ui)
