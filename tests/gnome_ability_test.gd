class_name GnomeAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Gnomo", 0, 1)
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _press_event() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_gnome_bonus_is_applied_once_for_each_difficulty_and_not_to_other_archetypes() -> void:
	for difficulty: int in range(3):
		for archetype: int in range(Game.ARCHETYPES.size()):
			Game.create_character("Prueba", archetype, difficulty)
			assert(int(Game.character.base_bonus) == Game.STRENGTH_BONUSES[difficulty] + (1 if archetype == 0 else 0))
			if archetype == 0:
				assert(str(Game.character.ability).contains("+1 al bono base") and str(Game.character.ability).contains("pasiva"))


func test_bonus_survives_refresh_and_restart_and_enters_normal_combat_totals() -> void:
	var ui: DungeonUi = _fixture()
	for iteration: int in range(5):
		ui.player_hud._refresh()
		Game.refresh_stats()
	assert(int(Game.character.base_bonus) == 3 and ui.player_hud.bonus_label.text == "3")
	var target: Cell = helper._monster(ui, RangedAttackTest.ORIGIN + Vector2i.UP)
	ui.world.player._encounter_cell = target
	ui.world.player.combat.begin(target.get_encounter())
	ui.world.player.combat.fight_round()
	helper._deliver(ui.player_dice_tray, [1, 1])
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(ui.world.player.combat.last_round.player_bonus == 3)
	assert(ui.world.player.combat.last_round.player_total == 7)
	assert(ui.world.player.combat.last_round.damage_to_monster == 3)
	var restarted: Dictionary = ui.level_actions.abandonment.restart_character()
	assert(int(restarted.base_bonus) == 3)
	await _dispose(ui)


func test_every_short_click_rejects_passive_activation_and_plays_exact_error_asset() -> void:
	var ui: DungeonUi = _fixture()
	var logger: Log = ui.get_node("Log") as Log
	var warnings: Array[int] = [0]
	Game.events.log_added.connect(func(level: int, _message: String) -> void:
		if level == Log.Level.WARNING:
			warnings[0] += 1)
	var before: Dictionary = Game.character.duplicate(true)
	for click: int in range(3):
		ui.player_hud._on_character_gui_input(_press_event())
		ui.player_hud._on_character_pressed()
		assert(warnings[0] == click + 1 and logger.error_sound.playing)
		assert(not ui.player_hud.character_button.button_pressed)
	assert(Game.character == before)
	assert(logger.error_sound.stream.resource_path == "res://resources/sounds/error.mp3")
	assert(logger.error_sound.volume_db == -10.0)
	var last: RichTextLabel = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(last.get_parsed_text().contains("no necesita activación"))
	await _dispose(ui)


func test_long_press_shows_read_only_ability_without_activation_or_error_sound() -> void:
	var ui: DungeonUi = _fixture()
	var before: int = ui.logs_container.get_child_count()
	var logger: Log = ui.get_node("Log") as Log
	ui.player_hud._on_character_gui_input(_press_event())
	await get_tree().create_timer(0.6).timeout
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
	assert(ui.player_hud.ability_details.portrait.texture == ui.player_hud.character_texture_rect.texture)
	assert(not (ui.player_hud.ability_details.get_node("Layer/Shade/Center/Frame/Panel/Margin/Content/Buttons/DiscardButton") as Button).visible)
	ui.player_hud._on_character_pressed()
	assert(ui.logs_container.get_child_count() == before and not logger.error_sound.playing)
	assert(int(Game.character.base_bonus) == 3)
	ui.player_hud.ability_details.close_details()
	ui.player_hud._on_character_gui_input(_press_event())
	ui.player_hud._on_character_pressed()
	assert(logger.error_sound.playing and ui.logs_container.get_child_count() == before + 1)
	await _dispose(ui)


func test_hold_is_cancelled_when_pointer_leaves_or_game_pauses() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud._on_character_gui_input(_press_event())
	ui.player_hud._cancel_character_hold()
	await get_tree().create_timer(0.6).timeout
	assert(not ui.player_hud.ability_details.visible)
	ui.player_hud._on_character_gui_input(_press_event())
	get_tree().paused = true
	await get_tree().create_timer(0.6).timeout
	assert(not ui.player_hud.ability_details.visible and not ui.player_hud._character_holding)
	get_tree().paused = false
	ui.player_hud._on_character_pressed()
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_other_archetypes_can_be_inspected_but_no_other_ability_is_activated() -> void:
	var ui: DungeonUi = _fixture()
	for archetype: int in range(1, Game.ARCHETYPES.size()):
		Game.create_character("Inspección", archetype, 1)
		ui.player_hud._refresh()
		ui.player_hud._character_holding = true
		ui.player_hud._on_character_hold_timeout()
		assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
		assert(ui.player_hud.ability_details.archetype_name.text == str(Game.character.ability_name))
		assert((ui.player_hud.get_node("%AbilityLabel") as Label).text == str(Game.character.ability_name))
		ui.player_hud.ability_details.close_details()
	assert(int(Game.character.archetype) == 10)
	var before: Dictionary = Game.character.duplicate(true)
	ui.player_hud._on_character_gui_input(_press_event())
	ui.player_hud._on_character_pressed()
	assert(Game.character == before)
	await _dispose(ui)


func test_existing_action_rejections_play_sound_but_normal_messages_and_queries_do_not() -> void:
	var ui: DungeonUi = _fixture()
	var logger: Log = ui.get_node("Log") as Log
	Log.info(Log.paint("Mensaje informativo: No puedes es solo texto de prueba.", Log.GOLD))
	assert(not logger.error_sound.playing)
	Game.add_object(ObjectCatalog.Objects.BOW)
	assert(not ui.world.ranged_attack.can_use(ObjectCatalog.Objects.BOW, null))
	assert(not logger.error_sound.playing)
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(logger.error_sound.playing)
	logger.error_sound.stop()
	assert(not ui.world.player.health_potion.try_use())
	assert(logger.error_sound.playing)
	logger.error_sound.stop()
	assert(not ui.world.player.drink_strength_potion())
	assert(logger.error_sound.playing)
	logger.error_sound.stop()
	ui.world.player.current_cell.monster = MonsterCatalog.get_by_index(1)
	ui.world.player._encounter_cell = ui.world.player.current_cell
	ui.world.player.combat.begin(ui.world.player.current_cell.monster)
	ui.world.player.combat.resolve_round([1, 1], [6, 6])
	assert(not logger.error_sound.playing)
	await _dispose(ui)
