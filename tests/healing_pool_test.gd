class_name HealingPoolTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player.combat.health = 40
	ui.world.player.current_cell.room_content = RoomCatalog.RoomContent.HEALING_POOL
	ui.world.player.current_cell.room_roll = 12
	ui.world.level.metadata.rooms[12]["count"] = 2
	ui.world.level.metadata.rooms[12]["used"] = 1
	ui.world.level.metadata.rooms[12]["consumed"] = 0
	ui._on_update_rooms(ui.world.level.metadata.rooms)
	Game.events.stats_changed.emit()
	return ui


func test_existing_action_heals_once_without_dice_or_changing_equipment_loot_or_maximum() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = ui.world.player.current_cell
	cell.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
	var inventory: Array = Game.character.inventory.duplicate()
	var equipment: Dictionary = Game.character.equipment.duplicate()
	_helper._deliver(ui.player_dice_tray, [2, 5])
	_helper._deliver(ui.enemy_dice_tray, [6, 1])
	var rolls: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
	ui.enemy_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
	var logs: int = ui.logs_container.get_child_count()
	assert(ui.room_hud.healing_pool_actions.visible and not ui.room_hud.healing_pool_drink_button.disabled)
	assert(ui.room_hud.healing_pool_actions == ui.room_hud.get_node("MarginContainer2/VBoxContainer/RoomActions/HealingPoolActions"))
	ui.room_hud.healing_pool_drink_button.pressed.emit()
	assert(ui.world.player.combat.health == 99 and Game.character.max_health == 99)
	assert(cell.healing_pool_used and cell.room_content == RoomCatalog.RoomContent.HEALING_POOL)
	assert(cell.room_inventory == [ObjectCatalog.Objects.IRON_AXE] and Game.character.inventory == inventory and Game.character.equipment == equipment)
	assert(rolls[0] == 0 and ui.player_dice_tray.last_values == [2, 5] and ui.enemy_dice_tray.last_values == [6, 1])
	assert(ui.room_hud.healing_pool_drink_button.disabled and ui.room_hud.room_name_label.text.contains("agotada"))
	assert(ui.world.level.metadata.rooms[12].consumed == 1 and ui.world.level.metadata.rooms[12].used == 1)
	assert(ui.room_cards.get_node("RoomCard12").room_consumed == 1)
	assert(ui.player_hud.current_health_label.text == "99" and ui.logs_container.get_child_count() == logs + 1)
	ui.room_hud.healing_pool_drink_button.pressed.emit()
	assert(not ui.world.player.drink_healing_pool() and ui.logs_container.get_child_count() == logs + 3)
	assert((ui.get_node("Log") as Log).error_sound.playing)
	await _helper._dispose(ui)


func test_full_health_does_not_spend_pool_then_damage_enables_it() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 99
	Game.events.stats_changed.emit()
	assert(ui.room_hud.healing_pool_drink_button.disabled)
	ui.room_hud.healing_pool_drink_button.pressed.emit()
	assert(not ui.world.player.current_cell.healing_pool_used and ui.world.level.metadata.rooms[12].consumed == 0)
	ui.world.player.combat.health = 98
	Game.events.stats_changed.emit()
	assert(not ui.room_hud.healing_pool_drink_button.disabled)
	assert(ui.world.player.drink_healing_pool())
	assert(ui.world.player.combat.health == 99)
	await _helper._dispose(ui)


func test_no_automatic_healing_on_entry_and_used_pool_stays_used_on_reentry() -> void:
	var ui: DungeonUi = _fixture()
	var pool: Cell = ui.world.player.current_cell
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(not ui.room_hud.healing_pool_actions.visible)
	assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.health == 40 and not pool.healing_pool_used)
	assert(ui.world.player.drink_healing_pool())
	ui.world.player.combat.health = 50
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
	ui.world.player._process(10.0)
	assert(pool.healing_pool_used and ui.world.player.combat.health == 50)
	assert(ui.room_hud.healing_pool_drink_button.disabled and not ui.world.player.drink_healing_pool())
	await _helper._dispose(ui)


func test_remote_consultation_is_read_only_even_with_another_pool_under_player() -> void:
	var ui: DungeonUi = _fixture()
	var remote: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	remote.room_content = RoomCatalog.RoomContent.HEALING_POOL
	assert(ui.world.selection.select_cell(remote.grid_position))
	assert(ui.room_hud.healing_pool_actions.visible and ui.room_hud.healing_pool_drink_button.disabled)
	ui.room_hud.healing_pool_drink_button.pressed.emit()
	assert(ui.world.player.combat.health == 40 and not remote.healing_pool_used and not ui.world.player.current_cell.healing_pool_used)
	remote.is_revealed = false
	ui.room_hud._refresh()
	assert(not ui.room_hud.healing_pool_actions.visible)
	ui.world.selection.clear()
	assert(not ui.room_hud.healing_pool_drink_button.disabled)
	assert(ui.world.player.drink_healing_pool())
	assert(not remote.healing_pool_used)
	await _helper._dispose(ui)


func test_pending_actions_combat_pause_death_monsters_and_busy_dice_never_spend_pool() -> void:
	for mode: int in range(23):
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var cell: Cell = player.current_cell
		match mode:
			0: player.is_moving = true
			1: player.global_position.x += 0.5
			2: player.is_building = true
			3: player.is_drawing_room = true
			4: player._approaching_encounter = true
			5: player.monster_travel_pending = true
			6: player.ranged_roll_pending = true
			7: player.trap_roll_pending = true
			8: player.chest_roll_pending = true
			9: player.ring_roll_pending = true
			10: player.combat.round_pending = true
			11: player.combat.healing_roll_pending = true
			12: player.combat.cloak_roll_pending = true
			13: get_tree().paused = true
			14: player.is_completed = true
			15: player.combat.health = 0
			16: cell.monster = MonsterCatalog.get_by_index(1)
			17: cell.is_rockfall = true
			18: cell.index = RoomCatalog.RoomType.BLOCK
			19: ui.player_dice_tray.request_roll(1)
			20: ui.enemy_dice_tray.request_roll(2)
			21: player.combat.begin(MonsterCatalog.get_by_index(1))
			22: player.escape_confirmation_pending = true
		var before: int = player.combat.health
		ui.room_hud._refresh()
		assert(ui.room_hud.healing_pool_drink_button.disabled)
		assert(not player.drink_healing_pool())
		ui.room_hud.healing_pool_drink_button.pressed.emit()
		assert(not cell.healing_pool_used and player.combat.health == before)
		assert(ui.world.level.metadata.rooms[12].consumed == 0)
		await _helper._dispose(ui)


func test_ring_bonus_applies_before_pool_and_pool_preserves_bonus_and_bear() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.max_health = 10
	ui.world.player.combat.health = 6
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.has_ring = true
	target.room_content = RoomCatalog.RoomContent.HEALING_POOL
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.magic_ring.pending and not ui.world.player.can_drink_healing_pool())
	_helper._deliver(ui.player_dice_tray, [4])
	ui.world.player.magic_ring._process(0.0)
	assert(Game.character.max_health == 14 and ui.world.player.combat.health == 10)
	assert(ui.world.player.drink_healing_pool())
	assert(Game.character.max_health == 14 and ui.world.player.combat.health == 14 and Game.character.ring_health_bonus == 4)
	assert(Game.character.has_bear and ui.player_hud.ring_card.visible)
	await _helper._dispose(ui)


func test_infinite_room_quota_still_has_one_use_per_cell_and_initialization_resets_it() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.level.metadata.rooms[12]["count"] = 0
	ui.world.level.metadata.rooms[12]["used"] = 0
	assert(ui.world.player.drink_healing_pool())
	assert(ui.world.player.current_cell.healing_pool_used and ui.world.level.metadata.rooms[12].consumed == 0)
	var other: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	other.room_content = RoomCatalog.RoomContent.HEALING_POOL
	other.room_roll = 12
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	ui.world.player.combat.health = 50
	assert(ui.world.player.drink_healing_pool())
	assert(other.healing_pool_used and ui.world.level.metadata.rooms[12].consumed == 0)
	other.initialize(4, 0, true)
	assert(not other.healing_pool_used)
	await _helper._dispose(ui)


func test_reentrant_stats_listener_cannot_spend_or_heal_twice() -> void:
	var ui: DungeonUi = _fixture()
	var nested: Array[bool] = []
	var listener: Callable = func() -> void: nested.append(ui.world.player.drink_healing_pool())
	Game.events.stats_changed.connect(listener)
	assert(ui.world.player.drink_healing_pool())
	Game.events.stats_changed.disconnect(listener)
	assert(nested == [false] and ui.world.level.metadata.rooms[12].consumed == 1)
	assert(ui.world.player.combat.health == 99)
	await _helper._dispose(ui)
