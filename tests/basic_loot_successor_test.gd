class_name BasicLootSuccessorTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	return helper._fixture()


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func _requests(ui: DungeonUi) -> Array[int]:
	var counts: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: counts[0] += 1)
	return counts


func _remote(ui: DungeonUi) -> Cell:
	return ui.world.level.cells[ui.world.player.grid_position + Vector2i(2, -2)]


func test_basic_table_has_exactly_36_entries_in_dice_order_and_excludes_extras() -> void:
	var basic: Array[int] = ObjectCatalog.get_basic_object_indices()
	assert(basic.size() == 36)
	for index: int in range(36):
		var coordinate: Vector2i = Vector2i(floori(float(index) / 6.0) + 1, index % 6 + 1)
		assert(basic[index] == int(ObjectCatalog.object_matrix[coordinate]))
	assert(ObjectCatalog.Objects.CEREMONIAL_DAGGER not in basic)
	assert(ObjectCatalog.Objects.LEATHER_DOUBLET not in basic and ObjectCatalog.Objects.RING not in basic)
	assert(ObjectCatalog.Objects.SORCERESS_BOLT not in basic and ObjectCatalog.Objects.MINOTAUR_CHARGE not in basic)


func test_skip_chain_checks_inventory_floor_local_floor_and_other_reservations() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	_remote(ui).room_inventory = [ObjectCatalog.Objects.LUCK_PENDAT]
	_remote(ui).is_revealed = false
	ui.world.level.cells[player.grid_position + Vector2i.RIGHT].chest_object_index = ObjectCatalog.Objects.MAGIC_VINE
	player.current_cell.room_inventory = [ObjectCatalog.Objects.MAGIC_SANDALS]
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	var requests: Array[int] = _requests(ui)
	assert(player.open_chest())
	helper._deliver(ui.player_dice_tray, [1, 2])
	assert(requests[0] == 1 and not player.chest_roll_pending)
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.MAGIC_SANDALS, ObjectCatalog.Objects.VAMPIRE_FANGS])
	await _dispose(ui)


func test_skip_chain_crosses_rows_in_the_original_table_order() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_remote(ui).room_inventory = [ObjectCatalog.Objects.VAMPIRE_FANGS, ObjectCatalog.Objects.TALKING_BOOTS]
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	var requests: Array[int] = _requests(ui)
	assert(player.open_chest())
	helper._deliver(ui.player_dice_tray, [1, 6])
	assert(player.current_cell.room_inventory == [ObjectCatalog.Objects.FLYING_DAGGERS])
	assert(requests[0] == 1 and not player.chest_roll_pending)
	await _dispose(ui)


func test_end_of_table_wraps_to_repeatable_rockfall_without_granting_bonus_items() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_remote(ui).room_inventory = [ObjectCatalog.Objects.ICE_STAFF]
	var target: Cell = player.level.cells[player.grid_position + Vector2i.UP * 2]
	target.treasures_remaining = 1
	var requests: Array[int] = _requests(ui)
	assert(player.open_ranged_treasures(target))
	player._start_ranged_treasure_roll(target)
	helper._deliver(ui.player_dice_tray, [6, 6])
	assert(requests[0] == 1 and not player.chest_roll_pending)
	assert(target.is_rockfall and target.room_inventory.is_empty() and not player.trap_roll_pending)
	assert(not Game.has_object(ObjectCatalog.Objects.CEREMONIAL_DAGGER))
	assert(not Game.has_object(ObjectCatalog.Objects.LEATHER_DOUBLET) and not Game.character.has_ring)
	await _dispose(ui)


func test_all_ordinary_items_present_terminates_at_rockfall_with_one_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = player.level.cells[player.grid_position + Vector2i.UP * 2]
	target.treasures_remaining = 1
	var rooms: Array[Cell] = []
	for cell: Cell in player.level.cells.values():
		if cell != player.current_cell and cell != target:
			rooms.append(cell)
	var cursor: int = 0
	for index: int in ObjectCatalog.get_basic_object_indices():
		if index == ObjectCatalog.Objects.ROCK_TRAP or Game.has_object(index):
			continue
		rooms[floori(float(cursor) / float(Cell.INVENTORY_CAPACITY))].room_inventory.append(index)
		cursor += 1
	var requests: Array[int] = _requests(ui)
	assert(player.open_ranged_treasures(target))
	player._start_ranged_treasure_roll(target)
	helper._deliver(ui.player_dice_tray, [1, 2])
	assert(requests[0] == 1 and target.is_rockfall and not player.chest_roll_pending)
	await _dispose(ui)


func test_full_room_preserves_resolved_substitute_until_space_is_freed() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_remote(ui).room_inventory = [ObjectCatalog.Objects.GREAT_STEEL_AXE]
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	var requests: Array[int] = _requests(ui)
	assert(player.open_chest())
	player.current_cell.room_inventory = [ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.BOMB, ObjectCatalog.Objects.STAFF, ObjectCatalog.Objects.FURY_POTION]
	helper._deliver(ui.player_dice_tray, [6, 5])
	assert(player.current_cell.chest_object_index == ObjectCatalog.Objects.ICE_STAFF)
	assert(player.current_cell.room_content == RoomCatalog.RoomContent.TREASSURE and not player.chest_roll_pending)
	player.current_cell.room_inventory.pop_back()
	assert(player.open_chest())
	assert(ObjectCatalog.Objects.ICE_STAFF in player.current_cell.room_inventory)
	assert(requests[0] == 1 and player.current_cell.chest_object_index == -1)
	await _dispose(ui)


func test_extra_items_and_ability_descriptors_cannot_enter_basic_successor_search() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.CEREMONIAL_DAGGER, ObjectCatalog.Objects.LEATHER_DOUBLET, ObjectCatalog.Objects.RING, ObjectCatalog.Objects.SORCERESS_BOLT, ObjectCatalog.Objects.MINOTAUR_CHARGE]:
		assert(ui.world.player._next_available_chest_object(index) == -1)
	await _dispose(ui)
