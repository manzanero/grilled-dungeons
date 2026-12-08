class_name DungeonItemUniquenessTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	return _helper._fixture()


func _requests(ui: DungeonUi) -> Array[int]:
	var counts: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: counts[0] += 1)
	return counts


func _remote(ui: DungeonUi) -> Cell:
	return ui.world.level.cells[ui.world.player.grid_position + Vector2i(2, -2)]


func test_chest_advances_past_item_in_hidden_room_without_another_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var remote: Cell = _remote(ui)
	remote.is_revealed = false
	remote.room_inventory.append(ObjectCatalog.Objects.GREAT_STEEL_AXE)
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	player.current_cell.room_roll = 3
	ui.world.level.metadata.rooms[3]["count"] = 1
	ui.world.level.metadata.rooms[3]["consumed"] = 0
	var requests: Array[int] = _requests(ui)
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [6, 5])
	assert(requests[0] == 1 and not ui.player_dice_tray.busy)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.ICE_STAFF])
	assert(player.current_cell.room_content == RoomCatalog.RoomContent.EMPTY)
	assert(not remote.is_revealed)
	assert(ui.player_dice_tray.last_values == [6, 5])
	assert(not player.chest_roll_pending and ui.world.level.metadata.rooms[3].consumed == 1)
	assert(remote.room_inventory == [ObjectCatalog.Objects.GREAT_STEEL_AXE])
	await _helper._dispose(ui)


func test_local_monster_loot_checks_entire_dungeon_and_each_previous_reward() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_remote(ui).room_inventory.append(ObjectCatalog.Objects.RUSTY_ARMOR)
	player.current_cell.treasures_remaining = 2
	var requests: Array[int] = _requests(ui)
	assert(player.open_monster_treasures())
	_helper._deliver(ui.player_dice_tray, [2, 4])
	assert(player.current_cell.treasures_remaining == 1 and requests[0] == 2)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.WITCH_DICE])
	_helper._deliver(ui.player_dice_tray, [2, 4])
	assert(requests[0] == 2)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.IRON_AXE])
	assert(player.current_cell.treasures_remaining == 0 and not player.chest_roll_pending)
	await _helper._dispose(ui)


func test_remote_monster_loot_advances_without_creating_items_under_player() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_remote(ui).room_inventory.append(ObjectCatalog.Objects.GREAT_STEEL_AXE)
	var target: Cell = player.level.cells[player.grid_position + Vector2i.UP * 2]
	target.treasures_remaining = 1
	var requests: Array[int] = _requests(ui)
	assert(player.open_ranged_treasures(target))
	player._start_ranged_treasure_roll(target)
	_helper._deliver(ui.player_dice_tray, [6, 5])
	assert(not player.chest_roll_pending and not ui.player_dice_tray.busy and requests[0] == 1)
	assert(target.room_inventory == [ObjectCatalog.Objects.ICE_STAFF])
	assert(target.treasures_remaining == 0 and player.current_cell.room_inventory.is_empty())
	await _helper._dispose(ui)


func test_consumed_health_potion_can_reappear_but_owned_or_dropped_one_cannot() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [4, 4])
	assert(player.pick_up_room_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(player._object_exists_in_dungeon(ObjectCatalog.Objects.HEALTH_POTION))
	assert(player.drop_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(player._object_exists_in_dungeon(ObjectCatalog.Objects.HEALTH_POTION))
	assert(player.pick_up_room_object(ObjectCatalog.Objects.HEALTH_POTION))
	player.combat.health = 80
	assert(player.health_potion.try_use())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(not player._object_exists_in_dungeon(ObjectCatalog.Objects.HEALTH_POTION))
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [4, 4])
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.HEALTH_POTION])
	assert(not player.chest_roll_pending)
	await _helper._dispose(ui)


func test_cached_rewards_reserve_uniqueness_but_own_cached_reward_is_delivered() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var remote: Cell = _remote(ui)
	remote.chest_object_index = ObjectCatalog.Objects.GREAT_STEEL_AXE
	player.current_cell.chest_object_index = ObjectCatalog.Objects.GREAT_STEEL_AXE
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	var requests: Array[int] = _requests(ui)
	assert(player.open_chest())
	assert(not player.chest_roll_pending and requests[0] == 0)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.ICE_STAFF])
	player.current_cell.chest_object_index = ObjectCatalog.Objects.RUSTY_ARMOR
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	assert(not player.chest_roll_pending and not ui.player_dice_tray.busy and requests[0] == 0)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.ICE_STAFF, ObjectCatalog.Objects.RUSTY_ARMOR])
	assert(remote.chest_object_index == ObjectCatalog.Objects.GREAT_STEEL_AXE)
	await _helper._dispose(ui)


func test_final_delivery_rechecks_global_uniqueness_without_another_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	ui.player_dice_tray._stop_pending()
	ui.player_dice_tray.state = DiceTray.State.READY
	_remote(ui).room_inventory.append(ObjectCatalog.Objects.GREAT_STEEL_AXE)
	assert(player._claim_chest_object(ObjectCatalog.Objects.GREAT_STEEL_AXE))
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.ICE_STAFF])
	assert(not player.chest_roll_pending and not ui.player_dice_tray.busy)
	player._on_chest_result([6, 5])
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.ICE_STAFF])
	await _helper._dispose(ui)


func test_companion_ownership_counts_and_collapse_remains_repeatable() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(player._object_exists_in_dungeon(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(Game.release_bear())
	assert(not player._object_exists_in_dungeon(ObjectCatalog.Objects.LOYAL_BEAR))
	_remote(ui).room_inventory.append(ObjectCatalog.Objects.LOYAL_BEAR)
	assert(player._object_exists_in_dungeon(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(not player._object_exists_in_dungeon(ObjectCatalog.Objects.ROCK_TRAP))
	await _helper._dispose(ui)
