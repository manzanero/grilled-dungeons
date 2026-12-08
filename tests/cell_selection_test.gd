class_name CellSelectionTest
extends Node

const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")


func _fixture() -> DungeonUi:
	Game.create_character("Explorador", 5, 1)
	Game.dungeon_id = 1
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	ui.world.player.set_process(false)
	return ui


func _target(ui: DungeonUi) -> Cell:
	return ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]


func test_unknown_cell_is_selectable_without_revealing_contents_or_moving() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	cell.is_revealed = false
	cell.monster = MonsterCatalog.get_by_index(1)
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.room_inventory.append(ObjectCatalog.Objects.STING_SWORD)
	cell.has_ring = true
	cell._update()
	var position_before: Vector3 = ui.world.player.global_position
	var logs_before: int = ui.logs_container.get_child_count()
	assert(ui.world.selection.select_cell(cell.grid_position))
	assert(ui.world.selection.selected_cell == cell and ui.world.selection._marker.visible)
	assert(ui.room_hud.room_name_label.text == "Casilla sin descubrir")
	assert(not ui.room_hud.enemy_stats.visible and not ui.room_hud.chest_actions.visible)
	assert(ui.room_hud.enemy_texture_rect.texture == null)
	for card: ObjectCard in ui.room_hud._room_cards:
		assert(not card.visible and card.activation_button.disabled)
	assert(not cell.is_revealed and cell.mesh_instance.mesh == null)
	assert(ui.world.player.global_position == position_before and not Game.character.has_ring)
	assert(ui.logs_container.get_child_count() == logs_before)
	await _dispose(ui)


func test_revealed_monster_is_information_only_and_clear_restores_current_room() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	cell.is_revealed = true
	cell.monster = MonsterCatalog.get_by_index(1)
	cell.room_content = RoomCatalog.RoomContent.MONSTER
	assert(ui.world.selection.select_cell(cell.grid_position))
	assert(ui.room_hud.enemy_stats.visible and ui.room_hud.enemy_name_label.text == "Golem")
	assert(ui.room_hud.health_bar.value == cell.monster.max_health)
	assert(ui.room_hud.selection_label.visible and not ui.room_hud.selection_label.text.is_empty())
	assert(not ui.world.player.combat.active and not ui.enemy_dice_tray.visible)
	assert(ui.room_hud._displayed_enemy == null)
	ui.world.selection.clear()
	assert(ui.world.selection.selected_cell == null and not ui.world.selection._marker.visible)
	assert(not ui.room_hud.enemy_stats.visible and not ui.room_hud.selection_label.visible)
	assert(ui.room_hud.room_name_label.text == "Sala Despejada")
	await _dispose(ui)


func test_remote_actions_are_blocked_and_clicking_player_cell_restores_actions() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	var current: Cell = ui.world.player.current_cell
	var item: int = ObjectCatalog.Objects.GREAT_STEEL_AXE
	cell.is_revealed = true
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.room_inventory.append(item)
	current.room_content = RoomCatalog.RoomContent.TREASSURE
	current.room_inventory.append(item)
	var inventory_before: Array = Game.character.inventory.duplicate()
	assert(ui.world.selection.select_cell(cell.grid_position))
	assert(ui.room_hud.chest_actions.visible and ui.room_hud.chest_open_button.disabled)
	assert(ui.room_hud._room_cards[0].visible and ui.room_hud._room_cards[0].activation_button.disabled)
	ui.room_hud._on_open_chest_pressed()
	ui.room_hud._on_pickup_requested(item)
	assert(not ui.world.player.chest_roll_pending and not ui.player_dice_tray.busy)
	assert(Game.character.inventory == inventory_before and item in current.room_inventory and item in cell.room_inventory)
	assert(ui.world.selection.select_cell(current.grid_position))
	assert(ui.world.selection.selected_cell == null and not ui.world.selection._marker.visible)
	assert(not ui.room_hud.selection_label.visible)
	assert(not ui.room_hud.chest_open_button.disabled and not ui.room_hud._room_cards[0].activation_button.disabled)
	# Clicking the player's cell again must not re-enter consultation.
	assert(ui.world.selection.select_cell(current.grid_position))
	assert(ui.world.selection.selected_cell == null and not ui.room_hud.selection_label.visible)
	ui.room_hud._on_pickup_requested(item)
	assert(item in Game.character.inventory and item not in current.room_inventory and item in cell.room_inventory)
	await _dispose(ui)


func test_starting_movement_or_combat_clears_selection_and_blocks_new_selection() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	assert(ui.world.selection.select_cell(cell.grid_position))
	ui.world.player.is_moving = true
	assert(ui.world.selection.selected_cell == null and not ui.world.selection._marker.visible)
	assert(not ui.world.selection.select_cell(cell.grid_position))
	ui.world.player.is_moving = false
	assert(ui.world.selection.select_cell(cell.grid_position))
	ui.world.player.combat.begin(MonsterCatalog.get_by_index(1))
	assert(ui.world.selection.selected_cell == null and not ui.world.selection._marker.visible)
	assert(not ui.world.selection.select_cell(cell.grid_position))
	await _dispose(ui)


func test_construction_traps_loot_completion_pause_and_off_center_block_selection() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	for property_name: String in ["is_building", "is_drawing_room", "trap_roll_pending", "chest_roll_pending", "is_completed"]:
		assert(ui.world.selection.select_cell(cell.grid_position))
		ui.world.player.set(property_name, true)
		ui.world.selection._process(0.0)
		assert(ui.world.selection.selected_cell == null and not ui.world.selection.select_cell(cell.grid_position))
		ui.world.player.set(property_name, false)
	ui.world.player.global_position += Vector3(0.1, 0.0, 0.0)
	assert(not ui.world.selection.select_cell(cell.grid_position))
	ui.world.player.global_position = ui.world.player.current_cell.global_position
	assert(ui.world.selection.select_cell(cell.grid_position))
	get_tree().paused = true
	ui.world.selection._process(0.0)
	assert(ui.world.selection.selected_cell == null and not ui.world.selection.select_cell(cell.grid_position))
	get_tree().paused = false
	assert(not ui.world.selection.select_cell(Vector2i(-1, -1)))
	await _dispose(ui)


func test_busy_dice_clear_and_block_selection() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	assert(ui.world.selection.select_cell(cell.grid_position))
	assert(ui.player_dice_tray.request_roll(2))
	assert(not ui.world.selection.can_select() and ui.world.selection.selected_cell == null)
	ui.world.selection._process(0.0)
	assert(not ui.world.selection._marker.visible)
	ui.player_dice_tray.cancel_roll()
	assert(ui.world.selection.can_select())
	await _dispose(ui)


func test_grid_picking_works_without_mesh_at_different_zoom_and_orbit() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	cell.is_revealed = false
	cell._update()
	ui.world.camera._focus = ui.world.player.current_cell.global_position + ui.world.camera.focus_offset
	for distance: float in [12.0, 22.0, 40.0]:
		ui.world.camera.distance = distance
		ui.world.camera.yaw = 0.3
		ui.world.camera.elevation = PI / 3.0
		ui.world.camera._update_camera()
		var point: Vector2 = ui.world.camera.camera.unproject_position(cell.global_position)
		ui.world.selection.select_at_screen(point)
		assert(ui.world.selection.selected_cell == cell and not cell.is_revealed)
		ui.world.selection.clear()
	await _dispose(ui)


func test_right_click_clears_but_right_drag_and_camera_zoom_preserve_selection() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _target(ui)
	var camera: Camera = ui.world.camera
	assert(ui.world.selection.select_cell(cell.grid_position))
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	button.pressed = true
	camera._unhandled_input(button)
	button.pressed = false
	camera._input(button)
	assert(ui.world.selection.selected_cell == null)
	assert(ui.world.selection.select_cell(cell.grid_position))
	button.pressed = true
	camera._unhandled_input(button)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(10.0, 0.0)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	camera._input(motion)
	button.pressed = false
	camera._input(button)
	assert(ui.world.selection.selected_cell == cell and not camera._is_panning)
	var distance: float = camera.distance
	button.button_index = MOUSE_BUTTON_WHEEL_UP
	button.pressed = true
	camera._unhandled_input(button)
	assert(camera.distance < distance and ui.world.selection.selected_cell == cell)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	ui.free()
	get_tree().paused = false
	await get_tree().create_timer(0.7).timeout
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	for child: Node in music.get_children():
		(child as AudioStreamPlayer).stop()
