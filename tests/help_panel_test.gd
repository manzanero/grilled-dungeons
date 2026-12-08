class_name HelpPanelTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	return helper._fixture()


func _layout() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_initial_help_and_button_state_match_the_scene_design() -> void:
	var ui: DungeonUi = _fixture()
	await _layout()
	assert(ui.help_panel.visible and ui.hide_help_button.button_pressed)
	assert(is_equal_approx(ui.hide_help_button.offset_transform_rotation, -PI))
	assert(ui.world_area.is_ancestor_of(ui.hide_help_button))
	assert(ui.world_area.is_ancestor_of(ui.get_node("%VirtualJoystickLeft")))
	assert(ui.world_area.is_ancestor_of(ui.get_node("%VirtualJoystickRight")))
	await _dispose(ui)


func test_hiding_help_expands_world_and_moves_controls_down_without_hiding_them() -> void:
	var ui: DungeonUi = _fixture()
	await _layout()
	var height: float = ui.world_area.size.y
	var button_y: float = ui.hide_help_button.global_position.y
	var left: VirtualJoystick = ui.get_node("%VirtualJoystickLeft") as VirtualJoystick
	var right: VirtualJoystick = ui.get_node("%VirtualJoystickRight") as VirtualJoystick
	var left_y: float = left.global_position.y
	var right_y: float = right.global_position.y
	ui.hide_help_button.button_pressed = false
	await _layout()
	assert(not ui.help_panel.visible)
	assert(ui.world_area.size.y > height + 200.0)
	assert(ui.hide_help_button.is_visible_in_tree() and left.is_visible_in_tree() and right.is_visible_in_tree())
	assert(ui.hide_help_button.global_position.y > button_y + 200.0)
	assert(left.global_position.y > left_y + 200.0 and right.global_position.y > right_y + 200.0)
	assert(is_zero_approx(ui.hide_help_button.offset_transform_rotation))
	# RenderSurface uses physical pixels, not the area's logical layout units.
	var screen: Transform2D = ui.get_viewport().get_screen_transform() * ui.world_area.get_global_transform_with_canvas()
	if screen.x.length() > 0.0 and screen.y.length() > 0.0:
		assert(is_equal_approx(ui.render_surface.size.y, maxf(2.0, roundf(ui.world_area.size.y * screen.y.length()))))
	await _dispose(ui)


func test_showing_help_restores_original_layout_and_arrow_without_affecting_gameplay() -> void:
	var ui: DungeonUi = _fixture()
	await _layout()
	var size_before: Vector2 = ui.world_area.size
	var button_position: Vector2 = ui.hide_help_button.global_position
	var coordinates: Vector2i = ui.world.player.grid_position
	var inventory: Array = Game.character.inventory.duplicate()
	var health: int = int(Game.character.health)
	ui.hide_help_button.button_pressed = false
	await _layout()
	ui.hide_help_button.button_pressed = true
	await _layout()
	assert(ui.help_panel.visible)
	assert(ui.world_area.size.is_equal_approx(size_before))
	assert(ui.hide_help_button.global_position.is_equal_approx(button_position))
	assert(is_equal_approx(ui.hide_help_button.offset_transform_rotation, -PI))
	assert(ui.world.player.grid_position == coordinates and not ui.world.player.is_moving)
	assert(Game.character.inventory == inventory and int(Game.character.health) == health)
	await _dispose(ui)


func test_repeated_toggles_keep_state_and_arrow_in_sync_without_rotation_drift() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in range(8):
		var shown: bool = index % 2 != 0
		ui.hide_help_button.button_pressed = shown
		await _layout()
		assert(ui.help_panel.visible == shown)
		assert(is_equal_approx(ui.hide_help_button.offset_transform_rotation, -PI if shown else 0.0))
	assert(ui.help_panel.visible)
	await _dispose(ui)
