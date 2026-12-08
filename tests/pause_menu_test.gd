class_name PauseMenuTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest
var master_gain_before: float


func _fixture() -> DungeonUi:
	master_gain_before = AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Master"))
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	return helper._fixture()


func _open(ui: DungeonUi) -> DungeonPauseMenu:
	(ui.get_node("%MenuButton") as Button).pressed.emit()
	assert(ui.level_actions.pause_menu.visible and get_tree().paused)
	return ui.level_actions.pause_menu


func _dispose(ui: DungeonUi) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(&"Master"), master_gain_before)
	await helper._dispose(ui)
	helper.free()


func test_existing_menu_button_pauses_movement_and_close_resumes_without_changes() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	assert(ui.world.player.move_to_adjacent(Vector2i.RIGHT))
	ui.world.player.set_process(true)
	var position: Vector3 = ui.world.player.global_position
	var menu: DungeonPauseMenu = _open(ui)
	await get_tree().create_timer(0.1).timeout
	assert(ui.world.player.global_position == position and Game.character.inventory == inventory)
	assert(menu.close_button.has_focus() and not ui.level_actions.confirmation.visible)
	menu.close_button.pressed.emit()
	assert(not get_tree().paused and not menu.visible)
	await get_tree().create_timer(0.1).timeout
	assert(ui.world.player.global_position != position)
	await _dispose(ui)


func test_slider_changes_master_volume_live_mutes_and_reopens_at_current_value() -> void:
	var ui: DungeonUi = _fixture()
	var preferences_before: String = PlayerPreferences.file_path
	PlayerPreferences.file_path = "user://qa_pause_volume_%d.cfg" % Time.get_ticks_usec()
	PlayerPreferences.load_preferences()
	var bus: int = AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_volume_linear(bus, 0.40)
	var menu: DungeonPauseMenu = _open(ui)
	assert(is_equal_approx(menu.volume_slider.value, 40.0) and menu.volume_label.text == "40%")
	menu.volume_slider.value = 30.0
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.30))
	assert(menu.volume_label.text == "30%" and get_tree().paused)
	menu.volume_slider.value = 0.0
	assert(is_zero_approx(AudioServer.get_bus_volume_linear(bus)))
	menu.volume_slider.value = 100.0
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(bus), 1.0))
	menu.volume_slider.value = 60.0
	menu.close_button.pressed.emit()
	_open(ui)
	assert(is_equal_approx(menu.volume_slider.value, 60.0))
	DirAccess.remove_absolute(PlayerPreferences.file_path)
	PlayerPreferences.file_path = preferences_before
	PlayerPreferences.load_preferences()
	await _dispose(ui)


func test_save_and_load_are_placeholders_without_changing_game_or_starting_dice() -> void:
	var ui: DungeonUi = _fixture()
	var character: Dictionary = Game.character.duplicate(true)
	var menu: DungeonPauseMenu = _open(ui)
	menu.save_button.pressed.emit()
	menu.load_button.pressed.emit()
	assert(Game.character == character and get_tree().paused and menu.visible)
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(ui.level_actions._pending == LevelActions.Action.NONE and not ui.level_actions._transitioning)
	assert(menu.save_button.text == "Guardar partida" and menu.load_button.text == "Cargar partida")
	await _dispose(ui)


func test_return_confirmation_keeps_pause_and_cancel_returns_to_pause_menu() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	var menu: DungeonPauseMenu = _open(ui)
	var visible_return_button: Button = menu.get_node("%ReturnToMenuButton2") as Button
	assert(menu.return_button == visible_return_button and visible_return_button.is_visible_in_tree())
	assert(not visible_return_button.disabled and visible_return_button.text == "Volver al menú")
	visible_return_button.pressed.emit()
	assert(not menu.visible and ui.level_actions.confirmation.visible and get_tree().paused)
	assert(ui.level_actions._pending == LevelActions.Action.MENU)
	assert(ui.level_actions.confirmation.dialog_text.contains("progreso"))
	ui.level_actions._cancel()
	assert(menu.visible and not ui.level_actions.confirmation.visible and get_tree().paused)
	assert(Game.character.inventory == inventory)
	menu.close_button.pressed.emit()
	assert(not get_tree().paused)
	await _dispose(ui)


func _press_escape() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_tree().root.push_input(event)
	event = event.duplicate() as InputEventKey
	event.pressed = false
	get_tree().root.push_input(event)


func test_esc_opens_pause_but_cancels_the_active_dialog_first() -> void:
	var ui: DungeonUi = _fixture()
	var actions: LevelActions = ui.level_actions
	_press_escape()
	await get_tree().process_frame
	assert(get_tree().paused and actions.pause_menu.visible and not actions.confirmation.visible)
	actions.pause_menu.return_button.pressed.emit()
	assert(actions.confirmation.visible and not actions.pause_menu.visible)
	_press_escape()
	await get_tree().process_frame
	assert(get_tree().paused and actions.pause_menu.visible and not actions.confirmation.visible)
	_press_escape()
	await get_tree().process_frame
	assert(not get_tree().paused and not actions.pause_menu.visible)
	await _dispose(ui)


func test_menu_preserves_pending_ranged_roll_and_its_generation() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = helper._monster(ui, RangedAttackTest.ORIGIN + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	var generation: int = ui.player_dice_tray._generation
	var health: int = target.get_encounter_health()
	var menu: DungeonPauseMenu = _open(ui)
	await get_tree().create_timer(0.15).timeout
	assert(ui.world.player.ranged_roll_pending and ui.player_dice_tray.busy)
	assert(ui.player_dice_tray._generation == generation and target.get_encounter_health() == health)
	menu.close_button.pressed.emit()
	assert(ui.world.player.ranged_roll_pending and ui.player_dice_tray._generation == generation)
	helper._deliver(ui.player_dice_tray, [1])
	assert(not ui.world.player.ranged_roll_pending and ui.world.player.is_moving)
	await _dispose(ui)


func test_menu_cannot_take_another_pause_or_replace_defeat_popup() -> void:
	var ui: DungeonUi = _fixture()
	get_tree().paused = true
	ui.level_actions.open_pause_menu()
	assert(not ui.level_actions.pause_menu.visible and not ui.level_actions._owns_pause)
	ui.level_actions.pause_menu.close_requested.emit()
	assert(get_tree().paused)
	get_tree().paused = false
	ui.world.player.combat.health = 0
	ui.level_actions._show_defeat()
	ui.level_actions.open_pause_menu()
	assert(not ui.level_actions.pause_menu.visible and ui.level_actions.defeat.visible)
	ui.level_actions.pause_menu.close_requested.emit()
	assert(get_tree().paused and ui.level_actions.defeat.visible)
	await _dispose(ui)


func test_scene_teardown_releases_menu_pause_and_living_abandonment_is_unchanged() -> void:
	var ui: DungeonUi = _fixture()
	var menu: DungeonPauseMenu = _open(ui)
	menu.close_button.pressed.emit()
	(ui.get_node("%LeaveButton") as Button).pressed.emit()
	assert(ui.level_actions.confirmation.visible and ui.level_actions._pending == LevelActions.Action.RESTART)
	ui.level_actions._cancel()
	_open(ui)
	ui.free()
	assert(not get_tree().paused)
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(&"Master"), master_gain_before)
	await get_tree().create_timer(0.7).timeout
	helper.free()


func _send_window_close() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)


func test_window_close_asks_before_quitting_and_cancel_preserves_roll() -> void:
	var auto_quit_before: bool = get_tree().auto_accept_quit
	var ui: DungeonUi = _fixture()
	var target: Cell = helper._monster(ui, RangedAttackTest.ORIGIN + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	var generation: int = ui.player_dice_tray._generation
	var dialog: DungeonDialog = ui.level_actions.quit_confirmation
	assert(not get_tree().auto_accept_quit and not dialog.visible)
	_send_window_close()
	_send_window_close()
	assert(dialog.visible and get_tree().paused and dialog.get_cancel_button().has_focus())
	await get_tree().create_timer(0.1).timeout
	assert(ui.player_dice_tray.busy and ui.player_dice_tray._generation == generation)
	dialog.get_cancel_button().pressed.emit()
	assert(not dialog.visible and not get_tree().paused and ui.world.player.ranged_roll_pending)
	await _dispose(ui)
	assert(get_tree().auto_accept_quit == auto_quit_before)


func test_window_close_preserves_the_underlying_return_dialog() -> void:
	var ui: DungeonUi = _fixture()
	var actions: LevelActions = ui.level_actions
	var menu: DungeonPauseMenu = _open(ui)
	menu.return_button.pressed.emit()
	assert(actions.confirmation.visible and actions._pending == LevelActions.Action.MENU)
	_send_window_close()
	assert(actions.quit_confirmation.visible and actions.confirmation.visible and get_tree().paused)
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	Input.parse_input_event(escape)
	await get_tree().process_frame
	assert(not actions.quit_confirmation.visible and actions.confirmation.visible and get_tree().paused)
	assert(actions._pending == LevelActions.Action.MENU)
	actions.confirmation.get_cancel_button().pressed.emit()
	assert(menu.visible and get_tree().paused)
	await _dispose(ui)
