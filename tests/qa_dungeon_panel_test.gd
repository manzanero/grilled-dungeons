class_name QaDungeonPanelTest
extends Node

var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = RangedAttackTest.new()
	add_child(_helper)
	return _helper._fixture()


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()


func test_touch_hold_opens_hidden_panel_and_close_returns_to_pause() -> void:
	var ui: DungeonUi = _fixture()
	var actions: LevelActions = ui.level_actions
	var pause: DungeonPauseMenu = actions.pause_menu
	assert(Game.qa_tools_enabled() and not actions.qa_panel.visible)
	actions.open_pause_menu()
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 3
	touch.pressed = true
	pause._on_qa_title_input(touch)
	assert(not pause._qa_hold.is_stopped() and pause._qa_hold.wait_time == 2.0)
	touch.pressed = false
	pause._on_qa_title_input(touch)
	pause._open_qa_after_hold()
	assert(not actions.qa_panel.visible and pause.visible)
	touch.pressed = true
	pause._on_qa_title_input(touch)
	await get_tree().create_timer(2.15).timeout
	assert(actions.qa_panel.visible and not pause.visible and get_tree().paused)
	actions.qa_panel._close_button.pressed.emit()
	assert(not actions.qa_panel.visible and pause.visible and get_tree().paused)
	pause.close_button.pressed.emit()
	assert(not get_tree().paused)
	await _dispose(ui)


func test_item_picker_is_searchable_and_respects_uniqueness_and_capacity() -> void:
	var ui: DungeonUi = _fixture()
	ui.level_actions.open_pause_menu()
	ui.level_actions._open_qa_panel()
	var qa: QaDungeonPanel = ui.level_actions.qa_panel
	assert(qa._items.item_count > 10)
	qa._refresh_items("Hacha")
	assert(qa._items.item_count > 0)
	var id: int = qa._items.get_selected_id()
	qa._add_item()
	assert(Game.has_object(id))
	var count: int = Game.character.inventory.size()
	qa._add_item()
	assert(Game.character.inventory.size() == count)
	for other: int in ObjectCatalog.object_data:
		if Game.character.inventory.size() == Game.INVENTORY_CAPACITY:
			break
		if other not in [id, ObjectCatalog.Objects.RING, ObjectCatalog.Objects.ROCK_TRAP, ObjectCatalog.Objects.LOYAL_BEAR] and not Game.has_object(other):
			Game.add_object(other)
	qa._refresh_items("Espada")
	for option: int in range(qa._items.item_count):
		if not Game.has_object(qa._items.get_item_id(option)):
			qa._items.select(option)
			qa._add_item()
			assert(qa._status.text == "El inventario está lleno.")
			break
	assert(Game.character.inventory.size() == Game.INVENTORY_CAPACITY)
	await _dispose(ui)


func test_queues_validate_atomically_and_feed_normal_roll_results() -> void:
	var ui: DungeonUi = _fixture()
	var p: DiceTray = ui.player_dice_tray
	var m: DiceTray = ui.enemy_dice_tray
	ui.level_actions.open_pause_menu()
	ui.level_actions._open_qa_panel()
	var qa: QaDungeonPanel = ui.level_actions.qa_panel
	assert(QaDungeonPanel.parse_faces("5463") == QaDungeonPanel.parse_faces("5, 4, 6, 3"))
	assert(QaDungeonPanel.parse_faces("54, 6 3") == [5, 4, 6, 3])
	assert(QaDungeonPanel.parse_faces("50") == [-1])
	qa._player_faces.text = "661"
	qa._monster_faces.text = "2"
	qa._apply_queues()
	qa._monster_faces.text = "7"
	qa._player_faces.text = "3"
	qa._apply_queues()
	assert(p.qa_faces == [6, 6, 1] and m.qa_faces == [2])
	qa._close()
	ui.level_actions.pause_menu.close_button.pressed.emit()
	assert(p.request_roll(2))
	await p.result_ready
	assert(p.last_values == [6, 6] and p.qa_faces == [1] and m.qa_faces == [2])
	assert((p.roller.dices[0] as Dice).upper_side() == 6)
	assert(p.request_reroll_lowest([6, 6]))
	await p.result_ready
	assert(p.last_values == [1, 6] and p.qa_faces.is_empty())
	assert(m.request_roll(1))
	await m.result_ready
	assert(m.last_values == [2] and m.qa_faces.is_empty())
	await get_tree().process_frame
	await _dispose(ui)


func test_health_buttons_restore_clamp_and_show_defeat_when_immortal_is_off() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	ui.level_actions.open_pause_menu()
	ui.level_actions._open_qa_panel()
	var qa: QaDungeonPanel = ui.level_actions.qa_panel
	var restore: Button = qa.get_node("%RestoreHealth") as Button
	var plus: Button = qa.get_node("%HealthPlus") as Button
	var minus: Button = qa.get_node("%HealthMinus") as Button
	assert(restore.get_parent() == plus.get_parent() and plus.get_parent() == minus.get_parent())
	assert(qa._player_faces.get_parent() == qa._monster_faces.get_parent())
	combat.health = 2
	plus.pressed.emit()
	assert(combat.health == 3)
	minus.pressed.emit()
	assert(combat.health == 2)
	restore.pressed.emit()
	plus.pressed.emit()
	assert(combat.health == int(Game.character.max_health))
	combat.health = 1
	qa._immortal.button_pressed = true
	minus.pressed.emit()
	assert(combat.health == 1 and qa.visible)
	qa._immortal.button_pressed = false
	minus.pressed.emit()
	await get_tree().process_frame
	assert(combat.health == 0 and not qa.visible and ui.level_actions.defeat.visible and get_tree().paused)
	await _dispose(ui)


func test_immortal_clamps_health_to_one_and_can_be_turned_off() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	ui.level_actions.open_pause_menu()
	ui.level_actions._open_qa_panel()
	var qa: QaDungeonPanel = ui.level_actions.qa_panel
	qa._immortal.button_pressed = true
	assert(combat.qa_immortal)
	qa._close()
	ui.level_actions.pause_menu.close_button.pressed.emit()
	combat.apply_environment_damage(1000, "Prueba", true)
	assert(combat.health == 1 and not ui.world.player.is_dead)
	ui.level_actions.open_pause_menu()
	ui.level_actions._open_qa_panel()
	qa._immortal.button_pressed = false
	qa._close()
	ui.level_actions.pause_menu.close_button.pressed.emit()
	combat.apply_environment_damage(1, "Prueba")
	assert(combat.health == 0 and ui.world.player.is_dead)
	await _dispose(ui)
