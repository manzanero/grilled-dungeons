class_name HealthFeedbackTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player.combat.health = 40
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	ui.world.health_feedback.clear()
	return ui


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active)
	return target


func test_real_health_delta_uses_existing_labels_exact_audio_and_no_stats_refresh_duplicates() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: HealthFeedback = ui.world.health_feedback
	ui.world.player.combat.apply_environment_damage(3, "Prueba")
	assert(feedback.active.size() == 1 and feedback.damage_label.visible)
	assert(feedback.active[0].label == ui.world.get_node("CanvasLayer/Control/DamageLabel"))
	assert(feedback.damage_label.text == "−3" and feedback.sounds[&"damage"].playing)
	assert((feedback.sounds[&"damage"].stream as AudioStreamMP3).data == HealthFeedback.DAMAGE_SOUND.data)
	assert(feedback.sounds.size() == 4)
	for sound: AudioStreamPlayer in feedback.sounds.values():
		assert(is_equal_approx(sound.volume_db, -10.0))
		assert(sound.playback_type == AudioServer.PLAYBACK_TYPE_STREAM)
	Game.events.stats_changed.emit()
	ui.room_hud._refresh()
	ui.player_hud._refresh()
	assert(feedback.active.size() == 1)
	ui.world.player.combat.health += 2
	assert(feedback.active.size() == 2 and feedback.healing_label.text == "+2" and feedback.healing_label.visible)
	assert(feedback.sounds[&"healing"].playing)
	assert((feedback.sounds[&"healing"].stream as AudioStreamMP3).data == HealthFeedback.HEALING_SOUND.data)
	assert(feedback.damage_label.position != feedback.healing_label.position)
	assert(feedback.damage_label.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	await _helper._dispose(ui)


func test_numbers_rise_fade_stay_at_initial_screen_origin_expire_and_reuse_originals() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: HealthFeedback = ui.world.health_feedback
	ui.world.player.combat.health -= 1
	var position: Vector2 = feedback.damage_label.position
	feedback._process(0.6)
	assert(feedback.damage_label.position.y < position.y and feedback.damage_label.modulate.a < 1.0)
	var before_move: Vector2 = feedback.damage_label.position
	ui.world.player.global_position.x += 1.0
	feedback._process(0.0)
	assert(feedback.damage_label.position.is_equal_approx(before_move))
	ui.world.camera.camera.global_position.x += 2.0
	feedback._process(0.0)
	assert(feedback.damage_label.position.is_equal_approx(before_move))
	feedback._process(0.5)
	assert(feedback.active.is_empty() and not feedback.damage_label.visible)
	ui.world.player.combat.health -= 1
	assert(feedback.active[0].label == feedback.damage_label and feedback.damage_label.modulate.a == 1.0)
	await _helper._dispose(ui)


func test_all_kinds_keep_rising_from_snapshot_even_after_source_is_removed() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: HealthFeedback = ui.world.health_feedback
	var source: Node3D = Node3D.new()
	ui.world.add_child(source)
	source.global_position = ui.world.player.global_position
	var positions: Array[Vector2] = []
	for kind: StringName in [&"damage", &"healing", &"inflict"]:
		feedback.present(kind, 1, source)
		positions.append(feedback.active.back().label.position)
	source.global_position.x += 5.0
	ui.world.camera.camera.global_position.x -= 2.0
	source.free()
	feedback._process(0.25)
	assert(feedback.active.size() == 3)
	for index: int in range(3):
		var label: Label = feedback.active[index].label
		assert(label.visible)
		assert(label.position.is_equal_approx(positions[index] + Vector2(0.0, -HealthFeedback.RISE * 0.25 / HealthFeedback.DURATION)))
	feedback._process(0.8)
	assert(feedback.active.is_empty())
	await _helper._dispose(ui)


func test_melee_enemy_damage_and_blocked_round_use_correct_target_and_sound() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _begin(ui)
	ui.world.player.combat.resolve_round([5, 6], [1, 1])
	var feedback: HealthFeedback = ui.world.health_feedback
	assert(feedback.active.size() == 1 and feedback.active[0].kind == &"inflict")
	assert(feedback.active[0].anchor == target and feedback.active[0].amount == 7)
	assert(feedback.damage_label.text == "−7" and feedback.sounds[&"inflict"].playing)
	assert((feedback.sounds[&"inflict"].stream as AudioStreamMP3).data == HealthFeedback.INFLICT_SOUND.data)
	feedback.clear()
	ui.world.player.combat.resolve_round([1, 1], [6, 6], true)
	assert(feedback.active.is_empty())
	ui.world.player.combat.resolve_round([3, 5], [3, 3])
	assert(feedback.active.is_empty())
	await _helper._dispose(ui)


func test_lethal_damage_caps_numbers_at_actual_lost_health_and_sandals_add_one_separately() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	ui.world.player.combat.health = 2
	ui.world.health_feedback.clear()
	ui.world.player.combat.apply_environment_damage(99, "Prueba mortal")
	var feedback: HealthFeedback = ui.world.health_feedback
	assert(ui.world.player.combat.health == 1)
	assert(feedback.active.size() == 2)
	assert(feedback.active[0].kind == &"damage" and feedback.active[0].amount == 2)
	assert(feedback.active[1].kind == &"healing" and feedback.active[1].amount == 1)
	assert(feedback.active[0].lane != feedback.active[1].lane)
	await _helper._dispose(ui)


func test_ranged_hits_at_original_target_and_late_results_do_not_duplicate() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	target.monster_health = 2
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [6])
	var feedback: HealthFeedback = ui.world.health_feedback
	assert(feedback.active.size() == 1 and feedback.active[0].anchor == target)
	assert(feedback.active[0].amount == 2 and feedback.active[0].kind == &"inflict")
	assert(target.get_encounter() == null)
	_helper._deliver(ui.player_dice_tray, [6])
	assert(feedback.active.size() == 1)
	await _helper._dispose(ui)


func test_monster_environment_damage_uses_impact_cell_and_zero_damage_is_silent() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	var traversal: MonsterTraversal = ui.world.ranged_attack.traversal
	traversal.current_cell = target
	traversal._enemy = target.monster
	traversal._health = 12
	target.room_content = RoomCatalog.RoomContent.SPRING_TRAP
	traversal._apply_environment(6)
	assert(ui.world.health_feedback.active.is_empty())
	traversal._apply_environment(1)
	assert(ui.world.health_feedback.active.size() == 1)
	assert(ui.world.health_feedback.active[0].anchor == target and ui.world.health_feedback.active[0].kind == &"inflict")
	await _helper._dispose(ui)


func test_simultaneous_heal_rewards_keep_distinct_labels_and_cleanup_clones() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.resolve_monster_defeat(target))
	var feedback: HealthFeedback = ui.world.health_feedback
	assert(feedback.active.size() == 3)
	var clone: Label = feedback.active[1].label
	for number: HealthFeedback.FloatingNumber in feedback.active:
		assert(number.kind == &"healing" and number.amount == 1)
	assert(feedback.active[0].label != clone and feedback.active[1].label != feedback.active[2].label)
	assert(feedback.active[0].label.position != clone.position)
	feedback._process(1.1)
	assert(feedback.active.is_empty() and not is_instance_valid(clone))
	assert(is_instance_valid(feedback.healing_label) and not feedback.healing_label.visible)
	await _helper._dispose(ui)


func test_ring_pool_and_health_potion_report_only_actual_gains() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.max_health = 50
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.has_ring = true
	target.room_content = RoomCatalog.RoomContent.HEALING_POOL
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	_helper._deliver(ui.player_dice_tray, [4])
	ui.world.player.magic_ring._process(0.0)
	assert(ui.world.health_feedback.active.size() == 1 and ui.world.health_feedback.active[0].amount == 4)
	assert(ui.world.player.drink_healing_pool())
	assert(ui.world.health_feedback.active.size() == 2 and ui.world.health_feedback.active[1].amount == 10)
	assert(not ui.world.player.drink_healing_pool())
	ui.world.player.combat.health -= 2
	ui.world.health_feedback.clear()
	assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(ui.world.player.health_potion.try_use())
	_helper._deliver(ui.player_dice_tray, [6, 6])
	assert(ui.world.health_feedback.active.size() == 1 and ui.world.health_feedback.active[0].amount == 2)
	await _helper._dispose(ui)


func test_high_dpi_overlay_preserves_label_style_and_projects_in_logical_coordinates() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: HealthFeedback = ui.world.health_feedback
	var template_font_size: int = feedback.damage_label.get_theme_font_size("font_size")
	feedback.set_display_scale(Vector2(2.5, 2.5))
	ui.world.player.combat.health -= 1
	var point: Vector2 = ui.world.camera.camera.unproject_position(ui.world.player.global_position + Vector3.UP * 1.3)
	var label_center: Vector2 = feedback.damage_label.position + feedback.damage_label.size * 0.5 + Vector2(0.0, 18.0)
	assert(label_center.is_equal_approx(point / 2.5))
	assert(feedback.damage_label.get_theme_font_size("font_size") == template_font_size)
	assert((feedback._overlay.get_parent() as CanvasLayer).custom_viewport == ui.world.get_viewport())
	feedback.set_display_scale(Vector2.ONE)
	label_center = feedback.damage_label.position + feedback.damage_label.size * 0.5 + Vector2(0.0, 18.0)
	assert(label_center.is_equal_approx(point))
	await _helper._dispose(ui)


func test_pause_freezes_ordinary_feedback_but_death_feedback_can_finish_and_clear() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: HealthFeedback = ui.world.health_feedback
	ui.world.player.combat.health -= 1
	get_tree().paused = true
	feedback._process(0.5)
	assert(feedback.active[0].age == 0.0 and feedback.sounds[&"damage"].stream_paused)
	get_tree().paused = false
	feedback._process(0.1)
	assert(not feedback.sounds[&"damage"].stream_paused)
	ui.world.player.combat.health = 0
	get_tree().paused = true
	feedback._process(1.1)
	assert(feedback.active.is_empty())
	feedback.clear()
	assert(not feedback.sounds[&"damage"].playing)
	await _helper._dispose(ui)
