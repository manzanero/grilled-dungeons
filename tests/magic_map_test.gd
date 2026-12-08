class_name MagicMapTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const MAP = ObjectCatalog.Objects.MAGIC_MAP
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	assert(Game.add_object(MAP))
	return ui


func _select_unknown(ui: DungeonUi, coordinates: Vector2i = Vector2i(9, 0)) -> Cell:
	var target: Cell = ui.world.level.cells[coordinates]
	target.initialize(0, 0, false, target.theme)
	target.monster = null
	assert(ui.world.selection.select_cell(coordinates))
	return target


func test_remote_diagonal_unknown_becomes_cross_without_movement_rolls_or_quotas() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = _select_unknown(ui)
	var position: Vector3 = player.global_position
	var current: Cell = player.current_cell
	var metadata: Dictionary = ui.world.level.metadata.duplicate(true)
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var blue: Array[int] = ui.player_dice_tray.last_values.duplicate()
	var red: Array[int] = ui.enemy_dice_tray.last_values.duplicate()
	assert(ui.world.selection.use_magic_map())
	target._update()
	assert(target.is_revealed and target.index == 4 and target.quarter_rotation == 0)
	assert(target.mesh_instance.mesh != null)
	for opened: bool in target.get_openned_ways():
		assert(opened)
	assert(target.room_content == RoomCatalog.RoomContent.EMPTY and target.monster == null)
	assert(target.room_roll == -1 and target.monster_roll == -1)
	assert(MAP not in Game.character.inventory and Game.character.equipment == equipment)
	assert(player.global_position == position and player.current_cell == current)
	assert(ui.world.level.current_cell == current and not player.is_moving)
	assert(ui.world.level.metadata == metadata)
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(ui.player_dice_tray.last_values == blue and ui.enemy_dice_tray.last_values == red)
	assert(ui.world.selection.selected_cell == target and ui.world.selection._marker.visible)
	assert(ui.room_hud.room_name_label.text != "Casilla sin descubrir")
	await _dispose(ui)


func test_inventory_card_uses_map_instead_of_equipping_and_only_once() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _select_unknown(ui, ui.world.player.grid_position + Vector2i.UP)
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var map_slot: int = Game.character.inventory.find(MAP)
	var card: ObjectCard = ui.player_hud._inventory_cards[map_slot]
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(target.is_revealed and target.index == 4)
	assert(MAP not in Game.character.inventory and Game.character.equipment == equipment)
	assert(not ui.world.selection.use_magic_map())
	assert(target.index == 4)
	await _dispose(ui)


func test_missing_selection_revealed_target_and_current_room_do_not_spend_map() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		if mode == 1:
			assert(ui.world.selection.select_cell(Vector2i(9, 0)))
		elif mode == 2:
			assert(ui.world.selection.select_cell(ui.world.player.grid_position))
		var logs: int = ui.logs_container.get_child_count()
		assert(not ui.world.selection.use_magic_map())
		assert(Game.character.inventory.count(MAP) == 1)
		assert(ui.logs_container.get_child_count() == logs + 1)
		var message: RichTextLabel = ui.logs_container.get_child(logs) as RichTextLabel
		assert(message.get_parsed_text().contains("No puedes usar el Mapa mágico"))
		await _dispose(ui)


func test_missing_item_and_outside_grid_target_cannot_transform() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _select_unknown(ui)
	assert(Game.remove_object(MAP))
	assert(not ui.world.selection.use_magic_map() and not target.is_revealed)
	assert(Game.add_object(MAP))
	var outside: Cell = Cell.new()
	outside.grid_position = Vector2i(-1, -1)
	outside.is_revealed = false
	ui.world.selection._selected_cell = outside
	assert(not ui.world.selection.use_magic_map())
	assert(MAP in Game.character.inventory and not outside.is_revealed)
	ui.world.selection.clear()
	outside.free()
	await _dispose(ui)


func test_pending_actions_pause_combat_movement_and_dice_never_spend_map() -> void:
	for mode: int in range(16):
		var ui: DungeonUi = _fixture()
		var target: Cell = _select_unknown(ui)
		var player: Player = ui.world.player
		match mode:
			0: get_tree().paused = true
			1: player.combat.health = 0
			2: player.is_completed = true
			3: player.is_moving = true
			4: player.combat.begin(MonsterCatalog.get_by_index(1))
			5: player.chest_roll_pending = true
			6: player.trap_roll_pending = true
			7: player.ranged_roll_pending = true
			8: player.is_building = true
			9: player.is_drawing_room = true
			10: player._approaching_encounter = true
			11: player.combat.healing_roll_pending = true
			12: assert(ui.player_dice_tray.request_roll(2))
			13: assert(ui.enemy_dice_tray.request_roll(2))
			14: player.global_position += Vector3(0.2, 0, 0)
			15: player.combat.round_pending = true
		assert(not ui.world.selection.use_magic_map())
		assert(MAP in Game.character.inventory and not target.is_revealed and target.index == 0)
		get_tree().paused = false
		await _dispose(ui)


func test_layout_transformation_preserves_theme_special_flags_and_contents() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _select_unknown(ui)
	target.has_ring = true
	target.is_exit = true
	target.dragon_cleared = true
	target.room_content = RoomCatalog.RoomContent.TREASSURE
	target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
	target.treasures_remaining = 1
	var theme: int = target.theme
	assert(ui.world.selection.use_magic_map())
	assert(target.theme == theme and target.has_ring and target.is_exit and target.dragon_cleared)
	assert(target.room_content == RoomCatalog.RoomContent.TREASSURE)
	assert(target.room_inventory == [ObjectCatalog.Objects.IRON_AXE] and target.treasures_remaining == 1)
	assert(not Game.character.has_ring and not ui.world.player.is_completed)
	await _dispose(ui)


func test_new_cross_is_traversable_without_construction_or_room_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = _select_unknown(ui, player.grid_position + Vector2i.UP)
	assert(ui.world.selection.use_magic_map())
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(player.current_cell == target and player.grid_position == target.grid_position)
	assert(not player.is_building and not player.is_drawing_room and not ui.player_dice_tray.busy)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
