class_name PreferencesGuideTest
extends Node

const NEW_GAME: PackedScene = preload("res://ui/new_game/new_game.tscn")
const HELPER = preload("res://tests/ranged_attack_test.gd")


func test_name_field_moves_above_keyboard_and_restores_layout() -> void:
	var setup: NewGame = NEW_GAME.instantiate() as NewGame
	add_child(setup)
	await get_tree().process_frame
	var original: Rect2 = setup.name_input.get_global_rect()
	var keyboard_top: float = original.end.y - 100.0
	setup._keep_name_above_keyboard(keyboard_top)
	assert(is_equal_approx(setup.name_input.get_global_rect().end.y, keyboard_top - 12.0))
	setup._keep_name_above_keyboard(keyboard_top)
	assert(is_equal_approx(setup.name_input.get_global_rect().end.y, keyboard_top - 12.0))
	setup._keep_name_above_keyboard(-1.0)
	assert(setup.name_input.get_global_rect().is_equal_approx(original))
	setup.free()


func test_three_authored_volume_sliders_route_and_persist_independently() -> void:
	var original: String = PlayerPreferences.file_path
	PlayerPreferences.file_path = "user://qa_volume_%d.cfg" % Time.get_ticks_usec()
	PlayerPreferences.load_preferences()
	var helper: RangedAttackTest = HELPER.new()
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	ui.level_actions.open_pause_menu()
	var menu: DungeonPauseMenu = ui.level_actions.pause_menu
	menu._sliders[0].value = 150
	menu._sliders[1].value = 30
	menu._sliders[2].value = 0
	assert(menu._values[0].text == "150%" and menu._values[1].text == "30%" and menu._values[2].text == "0%")
	PlayerPreferences.load_preferences()
	assert(is_equal_approx(PlayerPreferences.volume(PlayerPreferences.MASTER), 150.0))
	assert(is_equal_approx(PlayerPreferences.volume(PlayerPreferences.MUSIC), 30.0))
	assert(is_zero_approx(PlayerPreferences.volume(PlayerPreferences.EFFECTS)))
	assert(ui.player_dice_tray.roll_sound.bus == PlayerPreferences.EFFECTS)
	assert(ui.world.health_feedback.sounds[&"inflict"].bus == PlayerPreferences.EFFECTS)
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	assert((music.get_node("Menu") as AudioStreamPlayer).bus == PlayerPreferences.MUSIC)
	DirAccess.remove_absolute(PlayerPreferences.file_path)
	PlayerPreferences.file_path = original
	PlayerPreferences.load_preferences()
	await helper._dispose(ui)
	helper.free()


func test_help_transfers_pause_navigates_and_resumes_game() -> void:
	var helper: RangedAttackTest = HELPER.new()
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	ui.level_actions.open_pause_menu()
	var menu: DungeonPauseMenu = ui.level_actions.pause_menu
	menu.help_button.pressed.emit()
	var guide: DungeonGuide = ui.dungeon_guide
	assert(guide.visible and get_tree().paused and not menu.visible and guide._back.disabled)
	var total: int = DungeonGuide.PAGES.size()
	assert(guide._count.text == "1/%d" % total and guide.dialog_text.contains("anillo"))
	assert(not ui.world.player.move_to_adjacent(Vector2i.RIGHT))
	await get_tree().process_frame
	assert(guide._spotlight.hole.has_area())
	for index: int in range(1, DungeonGuide.PAGES.size()):
		guide.get_ok_button().pressed.emit()
		assert(guide.page == index)
		assert(guide._example.visible == (index >= DungeonGuide.FIRST_SCREENSHOT_PAGE and index < total - 1))
	assert(guide._count.text == "%d/%d" % [total, total] and guide.get_ok_button().disabled and guide.dialog_text.contains("Ayuda"))
	guide._back.pressed.emit()
	assert(guide._count.text == "%d/%d" % [total - 1, total])
	assert(guide.title == "Ataque a distancia" and guide._example.visible)
	guide._back.pressed.emit()
	assert(guide.title == "Golpe crítico" and guide._example.visible)
	guide.get_cancel_button().pressed.emit()
	assert(not guide.visible and not menu.visible and not get_tree().paused)
	ui.level_actions.open_pause_menu()
	menu.help_button.pressed.emit()
	assert(guide._count.text == "1/%d" % total)
	guide.get_cancel_button().pressed.emit()
	await helper._dispose(ui)
	helper.free()


func test_new_game_tutorial_defaults_and_explicit_replay() -> void:
	var settings_before: String = PlayerPreferences.file_path
	var saves_before: String = DungeonCheckpoint.default_file_prefix
	PlayerPreferences.file_path = "user://qa_guide_%d.cfg" % Time.get_ticks_usec()
	DungeonCheckpoint.default_file_prefix = PlayerPreferences.file_path.get_basename()
	PlayerPreferences.load_preferences()
	var tree: SceneTree = get_tree()
	var previous: Node = tree.current_scene
	for attempt: int in range(3):
		var setup: NewGame = NEW_GAME.instantiate() as NewGame
		tree.root.add_child(setup)
		tree.current_scene = setup
		assert(setup.portraits.get_child_count() == 11 and setup.selected_archetype == 5)
		assert(setup.tutorial_check.button_pressed == (attempt == 0))
		if attempt == 2:
			setup.tutorial_check.button_pressed = true
		setup.select_archetype(8)
		assert(setup.archetype_title.text == "Mago humano")
		assert(setup.result_label.text == Game.get_archetype_data(8).ability)
		for index: int in range(Game.ARCHETYPES.size()):
			var label: Label = setup.portraits.get_child(index).get_node("HeartTextureRect/HealthLabel") as Label
			assert(label.text == str(Game.get_archetype_data(index).max_health))
		setup.start_button.pressed.emit()
		await tree.scene_changed
		var ui: DungeonUi = tree.current_scene as DungeonUi
		await tree.process_frame
		assert(ui.level_intro.visible and not ui.dungeon_guide.visible)
		ui.level_intro.get_ok_button().pressed.emit()
		assert(ui.dungeon_guide.visible == (attempt != 1))
		if ui.dungeon_guide.visible:
			assert(not ui.mage_spell_choice.pending)
			ui.dungeon_guide.get_cancel_button().pressed.emit()
			PlayerPreferences.load_preferences()
			assert(PlayerPreferences.guide_seen())
		assert(ui.mage_spell_choice.pending and tree.paused)
		tree.current_scene = null
		ui.free()
	var store: DungeonCheckpoint = DungeonCheckpoint.new()
	for bank: int in range(2):
		if FileAccess.file_exists(store._path(0, bank)):
			DirAccess.remove_absolute(store._path(0, bank))
	DirAccess.remove_absolute(PlayerPreferences.file_path)
	PlayerPreferences.file_path = settings_before
	DungeonCheckpoint.default_file_prefix = saves_before
	PlayerPreferences.load_preferences()
	tree.current_scene = previous
