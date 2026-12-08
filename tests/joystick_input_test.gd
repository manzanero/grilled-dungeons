class_name JoystickInputTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const ACTIONS = [&"move_north", &"move_south", &"move_west", &"move_east", &"build_rotate_right", &"build_rotate_left", &"camera_zoom_in", &"camera_zoom_out"]
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	for action: StringName in ACTIONS:
		Input.action_release(action)
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	ui.joystick_input.set_process(false)
	return ui


func _stick(ui: DungeonUi, rotation: bool = false) -> VirtualJoystick:
	return ui.get_node("%VirtualJoystickRight" if rotation else "%VirtualJoystickLeft") as VirtualJoystick


func _touch(ui: DungeonUi) -> void:
	ui.joystick_input._input(InputEventScreenDrag.new())


func _dispose(ui: DungeonUi) -> void:
	for action: StringName in ACTIONS:
		Input.action_release(action)
	get_tree().paused = false
	await helper._dispose(ui)
	helper.free()


func test_touch_still_moves_when_help_is_hidden() -> void:
	var ui: DungeonUi = _fixture()
	ui.hide_help_button.button_pressed = false
	_stick(ui).pressed.emit()
	_touch(ui)
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(not ui.help_panel.visible)
	assert(ui.world.player.direction == Vector2i.UP and ui.world.player.is_moving)
	await _dispose(ui)


func test_guide_shows_both_sticks_and_restores_touch_visibility() -> void:
	var ui: DungeonUi = _fixture()
	var left: VirtualJoystick = _stick(ui)
	var right: VirtualJoystick = _stick(ui, true)
	for stick: VirtualJoystick in [left, right]:
		assert(stick.is_visible_in_tree() and stick.modulate.a > 0.0)
		assert(stick.visibility_mode == VirtualJoystick.VISIBILITY_WHEN_TOUCHED)
	ui.level_actions.open_pause_menu()
	ui.level_actions.pause_menu.help_button.pressed.emit()
	var guide: DungeonGuide = ui.dungeon_guide
	assert(guide.visible)
	for page: int in range(DungeonGuide.PAGES.size()):
		assert(guide.page == page)
		assert(left.visibility_mode == VirtualJoystick.VISIBILITY_ALWAYS and right.visibility_mode == VirtualJoystick.VISIBILITY_ALWAYS)
		if page < DungeonGuide.PAGES.size() - 1:
			guide.get_ok_button().pressed.emit()
	guide.get_cancel_button().pressed.emit()
	assert(not get_tree().paused)
	for stick: VirtualJoystick in [left, right]:
		assert(stick.is_visible_in_tree() and stick.modulate.a > 0.0)
		assert(stick.visibility_mode == VirtualJoystick.VISIBILITY_WHEN_TOUCHED)
	left.pressed.emit()
	_touch(ui)
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(ui.world.player.is_moving)
	await _dispose(ui)


func test_both_dead_zones_and_user_action_mappings_are_preserved() -> void:
	var ui: DungeonUi = _fixture()
	assert(is_equal_approx(_stick(ui).deadzone_ratio, 0.2))
	assert(is_equal_approx(_stick(ui, true).deadzone_ratio, 0.2))
	assert(_stick(ui).action_up == &"move_north" and _stick(ui).action_left == &"move_west")
	assert(_stick(ui, true).action_right == &"build_rotate_right")
	assert(_stick(ui, true).action_left == &"build_rotate_left")
	await _dispose(ui)


func test_touch_state_actions_move_one_tile_without_repeating_when_held() -> void:
	var ui: DungeonUi = _fixture()
	var origin: Vector2i = ui.world.player.grid_position
	_stick(ui).pressed.emit()
	_touch(ui)
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(ui.world.player.is_moving)
	ui.world.player._process(100.0)
	assert(ui.world.player.grid_position == origin + Vector2i.UP)
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving)
	await get_tree().process_frame
	await get_tree().process_frame
	_touch(ui)
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving and ui.world.player.grid_position == origin + Vector2i.UP)
	await _dispose(ui)


func test_diagonal_chooses_only_the_strongest_cardinal_direction() -> void:
	var ui: DungeonUi = _fixture()
	_stick(ui).pressed.emit()
	_touch(ui)
	Input.action_press(&"move_north", 0.9)
	Input.action_press(&"move_east", 0.6)
	ui.joystick_input._process(0.0)
	assert(ui.world.player.direction == Vector2i.UP and ui.world.player.is_moving)
	await _dispose(ui)


func test_keyboard_still_works_without_activating_the_touch_bridge() -> void:
	var ui: DungeonUi = _fixture()
	var event: InputEventAction = InputEventAction.new()
	event.action = &"move_west"
	event.pressed = true
	ui.world.player._unhandled_input(event)
	assert(ui.world.player.direction == Vector2i.LEFT and ui.world.player.is_moving)
	await _dispose(ui)


func test_rotation_and_keyboard_event_in_same_frame_are_not_duplicated() -> void:
	var ui: DungeonUi = _fixture()
	var turns: Array[int] = []
	ui.world.player.construction_rotation_requested.connect(func(turn: int) -> void: turns.append(turn))
	ui.world.player.is_building = true
	_stick(ui, true).pressed.emit()
	_touch(ui)
	Input.action_press(&"build_rotate_right")
	ui.joystick_input._process(0.0)
	var event: InputEventAction = InputEventAction.new()
	event.action = &"build_rotate_right"
	event.pressed = true
	ui.world.player._unhandled_input(event)
	assert(turns == [1])
	Input.action_release(&"build_rotate_right")
	await get_tree().process_frame
	_touch(ui)
	Input.action_press(&"build_rotate_left")
	ui.joystick_input._process(0.0)
	assert(turns == [1, -1])
	await _dispose(ui)


func test_actions_consumed_by_gui_are_not_polled_without_a_new_touch_frame() -> void:
	var ui: DungeonUi = _fixture()
	_stick(ui).pressed.emit()
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving)
	await _dispose(ui)


func test_releasing_the_joystick_prevents_late_actions() -> void:
	var ui: DungeonUi = _fixture()
	_stick(ui).pressed.emit()
	_stick(ui).released.emit(Vector2.ZERO)
	_touch(ui)
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving)
	await _dispose(ui)


func test_pause_clears_gesture_and_resume_does_not_replay_it() -> void:
	var ui: DungeonUi = _fixture()
	_stick(ui).pressed.emit()
	_touch(ui)
	get_tree().paused = true
	Input.action_press(&"move_north")
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving)
	get_tree().paused = false
	_touch(ui)
	ui.joystick_input._process(0.0)
	assert(not ui.world.player.is_moving)
	await _dispose(ui)


func test_rotation_is_ignored_outside_building_and_during_movement() -> void:
	var ui: DungeonUi = _fixture()
	var turns: Array[int] = []
	ui.world.player.construction_rotation_requested.connect(func(turn: int) -> void: turns.append(turn))
	ui.world.player.apply_control_action(&"build_rotate_right")
	ui.world.player.is_building = true
	ui.world.player.is_moving = true
	ui.world.player.apply_control_action(&"build_rotate_left")
	assert(turns.is_empty())
	await _dispose(ui)


func test_all_four_physical_keyboard_directions_remain_supported() -> void:
	for binding: Array in [[KEY_W, Vector2i.UP], [KEY_S, Vector2i.DOWN], [KEY_A, Vector2i.LEFT], [KEY_D, Vector2i.RIGHT]]:
		var ui: DungeonUi = _fixture()
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = int(binding[0])
		event.pressed = true
		ui.world.player._unhandled_input(event)
		assert(ui.world.player.direction == binding[1] and ui.world.player.is_moving)
		await _dispose(ui)


func test_right_stick_vertical_actions_zoom_without_turning_or_moving() -> void:
	var ui: DungeonUi = _fixture()
	var camera: Camera = ui.world.camera
	var original: float = camera.distance
	var turns: Array[int] = []
	var stick: VirtualJoystick = _stick(ui, true)
	assert(stick.action_up == &"camera_zoom_in" and InputMap.has_action(stick.action_up))
	assert(stick.action_down == &"camera_zoom_out" and InputMap.has_action(stick.action_down))
	ui.world.player.is_building = true
	ui.world.player.construction_rotation_requested.connect(func(turn: int) -> void: turns.append(turn))
	stick.pressed.emit()
	_touch(ui)
	Input.action_press(stick.action_up, 0.9)
	Input.action_press(stick.action_right, 0.6)
	ui.joystick_input._process(0.05)
	var after_first: float = camera.distance
	assert(after_first < original and turns.is_empty())
	await get_tree().process_frame
	ui.joystick_input._process(0.05)
	assert(camera.distance < after_first and turns.is_empty())
	Input.action_release(stick.action_up)
	Input.action_release(stick.action_right)
	await get_tree().process_frame
	_touch(ui)
	Input.action_press(stick.action_down)
	var before_out: float = camera.distance
	ui.joystick_input._process(0.05)
	assert(camera.distance > before_out and not ui.world.player.is_moving)
	var distance_after_zoom: float = camera.distance
	stick.released.emit(Vector2.ZERO)
	ui.joystick_input._process(0.05)
	assert(camera.distance == distance_after_zoom)
	stick.pressed.emit()
	get_tree().paused = true
	ui.joystick_input._process(0.05)
	get_tree().paused = false
	ui.joystick_input._process(0.05)
	assert(camera.distance == distance_after_zoom)
	camera.zoom_by_steps(100)
	assert(camera.distance == camera.max_distance)
	camera.zoom_by_steps(-100)
	assert(camera.distance == camera.min_distance)
	await _dispose(ui)


func test_right_stick_orbits_both_ways_and_returns_without_resetting_zoom() -> void:
	var ui: DungeonUi = _fixture()
	var camera: Camera = ui.world.camera
	var stick: VirtualJoystick = _stick(ui, true)
	var distance: float = camera.distance
	stick.pressed.emit()
	for action: StringName in [stick.action_left, stick.action_right]:
		Input.action_press(action)
		ui.joystick_input._process(0.05)
		camera._process(0.25)
		assert(camera.elevation < PI / 2.0)
		assert(camera.yaw > 0.0 if action == stick.action_left else camera.yaw < 0.0)
		Input.action_release(action)
	stick.released.emit(Vector2.ZERO)
	ui.joystick_input._process(0.05)
	camera._process(2.0)
	assert(is_zero_approx(camera.yaw) and is_equal_approx(camera.elevation, PI / 2.0))
	assert(camera.distance == distance and not ui.world.player.is_moving)
	await _dispose(ui)


func test_touch_does_not_bypass_pending_combat_round_or_defeat() -> void:
	for dead: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		if dead:
			Game.character.health = 0
		else:
			ui.world.player.combat.round_pending = true
		_stick(ui).pressed.emit()
		_touch(ui)
		Input.action_press(&"move_north")
		ui.joystick_input._process(0.0)
		assert(not ui.world.player.is_moving)
		await _dispose(ui)
