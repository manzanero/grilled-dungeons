class_name ArcherAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture(bow: int = ObjectCatalog.Objects.BOW) -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Elfo", 4, 1)
	Game.add_object(bow)
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _target(ui: DungeonUi, opening: bool) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	if opening:
		var rules: EncounterRangedOpeningTest = EncounterRangedOpeningTest.new()
		rules.helper = helper
		target = rules._preview(ui)
		rules.free()
	else:
		assert(ui.world.selection.select_cell(target.grid_position))
	return target


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func _has_log(ui: DungeonUi, text: String) -> bool:
	for child: Node in ui.logs_container.get_children():
		if (child as RichTextLabel).get_parsed_text().contains(text):
			return true
	return false


func test_only_elf_and_both_bows_get_two_without_changing_base_bonus() -> void:
	for difficulty: int in range(3):
		for archetype: int in range(Game.ARCHETYPES.size()):
			Game.create_character("Prueba", archetype, difficulty)
			for object_index: int in ObjectCatalog.object_data:
				var expected: int = 2 if archetype == 4 and object_index in [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.ELVEN_BOW] else 0
				assert(Game.ranged_damage_bonus(object_index) == expected)
			Game.refresh_stats()
			assert(int(Game.character.base_bonus) == Game.STRENGTH_BONUSES[difficulty] + (1 if archetype == 0 else 0))


func test_all_faces_both_bows_and_both_attack_modes_add_two_once_and_show_real_faces() -> void:
	for bow: int in [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.ELVEN_BOW]:
		for opening: bool in [false, true]:
			for face: int in range(1, 7):
				var ui: DungeonUi = _fixture(bow)
				var target: Cell = _target(ui, opening)
				Game.character.base_bonus = 40
				assert(ui.world.ranged_attack.try_use(bow))
				assert(ui.player_dice_tray._count == 1 and ui.player_dice_tray._result_bonuses == [2])
				assert(ui.player_dice_tray.values_label.tooltip_text.contains("+ 2 de Arquero"))
				helper._deliver(ui.player_dice_tray, [face])
				assert(target.monster_health == 12 - face - 2)
				assert(ui.player_dice_tray.last_values == [face])
				assert(ui.player_dice_tray.values_label.get_parsed_text() == "%d + 2 = %d" % [face, face + 2])
				assert(_has_log(ui, "%d + 2 = %d de daño" % [face, face + 2]))
				assert(ui.world.health_feedback.active.back().amount == face + 2)
				assert(ui.world.player.combat.health == 8 and int(Game.character.base_bonus) == 40)
				await _dispose(ui)


func test_bonus_can_kill_and_rewards_only_once_with_capped_actual_damage() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, opening)
		target.monster_health = 3
		if opening:
			ui.world.construction.preview.monster.max_health = 3
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		helper._deliver(ui.player_dice_tray, [4])
		assert(target.get_encounter() == null and target.treasures_remaining == 2)
		assert(int(ui.world.level.metadata.monsters[7].killed) == 1)
		assert(ui.world.health_feedback.active[0].amount == 3)
		assert(not ui.world.player.resolve_monster_defeat(target))
		assert(ObjectCatalog.Objects.BOW in Game.character.inventory)
		await _dispose(ui)


func test_other_ranged_items_never_receive_archer_bonus() -> void:
	for item: int in [ObjectCatalog.Objects.FIRE_BALL, ObjectCatalog.Objects.FLYING_DAGGERS, ObjectCatalog.Objects.BOMB]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, false)
		assert(Game.add_object(item))
		var count: int = ObjectCatalog.get_object_by_index(item).use_dice
		var faces: Array[int] = []
		faces.resize(count)
		faces.fill(1)
		assert(ui.world.ranged_attack.try_use(item))
		assert(ui.player_dice_tray._result_bonuses == [0])
		helper._deliver(ui.player_dice_tray, faces)
		assert(target.monster_health == 12 - count)
		assert(ui.world.health_feedback.active.back().amount == count)
		await _dispose(ui)


func test_cancel_failure_invalid_and_late_results_do_not_apply_or_accumulate_bonus() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui, true)
	for failure: int in range(3):
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		match failure:
			0: ui.player_dice_tray.cancel_roll()
			1: ui.player_dice_tray._fail("Prueba")
			2: helper._deliver(ui.player_dice_tray, [0])
		assert(target.get_encounter_health() == 12)
		assert(not ui.world.player.combat.opening_shot_used)
		assert(ui.world.ranged_attack._shot_damage_bonus == 0)
		helper._deliver(ui.player_dice_tray, [6])
		assert(target.get_encounter_health() == 12)
		ui.world.player._process(100.0)
		assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	helper._deliver(ui.player_dice_tray, [2])
	assert(target.monster_health == 8)
	await _dispose(ui)


func test_normal_combat_round_uses_only_normal_bonus_and_does_not_keep_bow_damage_bonus() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui, true)
	Game.character.base_bonus = 5
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	helper._deliver(ui.player_dice_tray, [2])
	ui.world.player._process(100.0)
	assert(ui.world.player.combat.enemy_health == 8)
	ui.world.ranged_attack._process(0.0)
	assert(ui.player_dice_tray._result_bonuses == [5])
	helper._deliver(ui.player_dice_tray, [1, 1])
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(ui.world.player.combat.last_round.player_bonus == 5)
	assert(ui.world.player.combat.last_round.player_total == 9)
	assert(ui.world.player.combat.enemy_health == 3)
	assert(int(Game.character.base_bonus) == 5 and Game.ranged_damage_bonus(ObjectCatalog.Objects.BOW) == 2)
	await _dispose(ui)


func test_same_character_keeps_bonus_on_later_encounters_without_spending_uses() -> void:
	var ui: DungeonUi = _fixture()
	for encounter: int in range(2):
		_target(ui, true)
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		helper._deliver(ui.player_dice_tray, [2])
		ui.world.player._process(100.0)
		assert(ui.world.player.combat.enemy_health == 8)
		ui.combat_dice_sequence.cancel()
		ui.world.player.combat.escape()
		ui.world.player._process(100.0)
		Game.refresh_stats()
		assert(Game.ranged_damage_bonus(ObjectCatalog.Objects.BOW) == 2)
	await _dispose(ui)


func test_passive_portrait_rejects_with_sound_and_long_press_only_explains() -> void:
	var ui: DungeonUi = _fixture()
	var before: Dictionary = Game.character.duplicate(true)
	ui.player_hud._on_character_pressed()
	assert(Game.character == before and (ui.get_node("Log") as Log).error_sound.playing)
	assert(_has_log(ui, "habilidad pasiva"))
	(ui.get_node("Log") as Log).error_sound.stop()
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible and Game.character == before)
	assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)
