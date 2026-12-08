class_name FloorObjectSpritesTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	await get_tree().process_frame
	return ui


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func _assert_slots(cell: Cell, expected: Array[int]) -> void:
	assert(cell.floor_item_sprites.size() == 4)
	for index: int in range(4):
		var sprite: Sprite3D = cell.floor_item_sprites[index]
		assert(sprite.position == Vector3.ZERO)
		assert(sprite.global_position == (sprite.get_parent() as Marker3D).global_position)
		assert(sprite.visible == (index < expected.size()))
		if index < expected.size():
			assert(sprite.texture == ObjectCatalog.get_texture(expected[index]))
			assert(is_equal_approx(sprite.pixel_size * maxi(sprite.texture.get_width(), sprite.texture.get_height()), 1.0))
		else:
			assert(sprite.texture == null)


func test_all_four_sprites_are_centered_in_distinct_authored_markers() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.player.current_cell
	var positions: Array[Vector3] = []
	for sprite: Sprite3D in cell.floor_item_sprites:
		assert(sprite.position == Vector3.ZERO and sprite.global_position not in positions)
		positions.append(sprite.global_position)
	_assert_slots(cell, [])
	await _dispose(ui)


func test_assigning_zero_to_four_objects_updates_icons_and_clears_unused_slots() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.player.current_cell
	var items: Array[int] = [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION]
	for count: int in [4, 2, 0, 1, 3, 4, 0]:
		cell.room_inventory = items.slice(0, count)
		await get_tree().process_frame
		_assert_slots(cell, items.slice(0, count))
	await _dispose(ui)


func test_dropping_and_picking_up_refreshes_immediately_and_compacts_remaining_objects() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.player.current_cell
	var items: Array[int] = [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION]
	for index: int in items:
		if not Game.has_object(index):
			assert(Game.add_object(index))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	for count: int in range(4):
		assert(ui.world.player.drop_object(items[count]))
		_assert_slots(cell, items.slice(0, count + 1))
	assert(Game.add_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(not ui.world.player.drop_object(ObjectCatalog.Objects.FIRE_BALL))
	_assert_slots(cell, items)
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.IRON_AXE))
	_assert_slots(cell, [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION])
	for index: int in [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION]:
		assert(ui.world.player.pick_up_room_object(index))
	_assert_slots(cell, [])
	await _dispose(ui)


func test_chest_reward_appears_on_floor_and_disappears_when_collected() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.player.current_cell
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(ui.world.player.open_chest())
	helper._deliver(ui.player_dice_tray, [1, 2])
	_assert_slots(cell, [ObjectCatalog.Objects.FIRE_BALL])
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.FIRE_BALL))
	_assert_slots(cell, [])
	await _dispose(ui)


func test_remote_monster_loot_updates_its_own_cell_without_moving_items_to_player() -> void:
	var ui: DungeonUi = await _fixture()
	var origin: Cell = ui.world.player.current_cell
	var remote: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP * 2]
	remote.treasures_remaining = 2
	assert(ui.world.player.open_ranged_treasures(remote))
	await get_tree().process_frame
	helper._deliver(ui.player_dice_tray, [1, 2])
	_assert_slots(remote, [ObjectCatalog.Objects.FIRE_BALL])
	helper._deliver(ui.player_dice_tray, [1, 4])
	_assert_slots(remote, [ObjectCatalog.Objects.FIRE_BALL, ObjectCatalog.Objects.MAGIC_VINE])
	_assert_slots(origin, [])
	assert(ui.world.player.current_cell == origin and not Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	await _dispose(ui)


func test_hidden_rooms_do_not_leak_objects_and_reveal_restores_them() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_inventory = [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.CEREMONIAL_DAGGER, ObjectCatalog.Objects.LEATHER_DOUBLET]
	cell.is_revealed = false
	await get_tree().process_frame
	_assert_slots(cell, [])
	assert(cell.room_inventory.size() == 3)
	cell.is_revealed = true
	await get_tree().process_frame
	_assert_slots(cell, cell.room_inventory)
	await _dispose(ui)


func test_collapse_and_reinitialization_remove_stale_icons() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_inventory = [ObjectCatalog.Objects.MAGIC_SWORD]
	await get_tree().process_frame
	_assert_slots(cell, cell.room_inventory)
	cell.collapse_by_rocks()
	await get_tree().process_frame
	_assert_slots(cell, [])
	cell.initialize(4, 0, true)
	await get_tree().process_frame
	_assert_slots(cell, [])
	await _dispose(ui)


func test_room_rotation_never_moves_the_authored_floor_markers() -> void:
	var ui: DungeonUi = await _fixture()
	var cell: Cell = ui.world.player.current_cell
	cell.room_inventory = [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD]
	await get_tree().process_frame
	var positions: Array[Vector3] = []
	for sprite: Sprite3D in cell.floor_item_sprites:
		positions.append(sprite.global_position)
	cell.quarter_rotation = 3
	await get_tree().process_frame
	for index: int in range(4):
		assert(cell.floor_item_sprites[index].global_position == positions[index])
	_assert_slots(cell, cell.room_inventory)
	await _dispose(ui)
