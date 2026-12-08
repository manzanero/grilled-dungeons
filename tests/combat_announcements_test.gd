class_name CombatAnnouncementsTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	ui.world.combat_announcements.set_process(false)
	return ui


func _begin(ui: DungeonUi) -> void:
	ui.world.player.combat.begin(MonsterCatalog.get_by_index(1))


func _dispose(ui: DungeonUi) -> void:
	get_tree().paused = false
	await helper._dispose(ui)
	helper.free()


func test_idle_labels_are_hidden_keep_authored_style_and_never_capture_input() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	assert(not feedback.combat_label.visible and not feedback.assault_label.visible)
	assert(feedback.combat_label == ui.world.get_node("CanvasLayer/Control/CombatLabel"))
	assert(feedback.assault_label == ui.world.get_node("CanvasLayer/Control/AsaultLabel"))
	assert(feedback.combat_label.text == "¡Empieza el combate!")
	assert(feedback.combat_label.get_theme_font_size("font_size") == 42)
	assert(feedback.assault_label.get_theme_font_size("font_size") == 32)
	assert(feedback.combat_label.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(feedback.assault_label.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(feedback.critical_label == ui.world.get_node("CanvasLayer/Control/CriticLabel"))
	assert(not feedback.critical_label.visible and feedback.critical_label.text == "¡Crítico!")
	assert(feedback.critical_label.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(ui.world.get_node("CanvasLayer/Control").get_child_count() == 7)
	await _dispose(ui)


func test_combat_intro_appears_once_per_generation_not_on_hud_or_stats_refreshes() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	var started: Array[String] = []
	feedback.announcement_started.connect(func(kind: StringName, round_index: int) -> void: started.append("%s:%d" % [kind, round_index]))
	_begin(ui)
	assert(started == ["combat:0"] and feedback.combat_label.visible)
	feedback._process(0.3)
	for attempt: int in range(4):
		ui.world.player.combat.changed.emit()
		Game.events.stats_changed.emit()
		ui.room_hud._refresh()
	assert(started == ["combat:0"] and is_equal_approx(feedback.age, 0.3))
	await _dispose(ui)


func test_first_round_is_queued_without_overlap_or_delaying_the_real_dice() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	var started: Array[String] = []
	feedback.announcement_started.connect(func(kind: StringName, round_index: int) -> void: started.append("%s:%d" % [kind, round_index]))
	_begin(ui)
	ui.world.player.combat.fight_round()
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray.busy)
	assert(feedback.combat_label.visible and not feedback.assault_label.visible)
	assert(started == ["combat:0"])
	feedback._process(CombatAnnouncements.DURATION + 0.01)
	assert(not feedback.combat_label.visible and feedback.assault_label.visible)
	assert(feedback.assault_label.text == "¡Asalto 1!")
	assert(started == ["combat:0", "round:1"])
	await _dispose(ui)


func test_labels_rise_fade_expire_and_reuse_the_scene_nodes() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	var initial: Vector2 = feedback.combat_label.position
	feedback._process(0.8)
	assert(feedback.combat_label.position.y < initial.y)
	assert(feedback.combat_label.modulate.a > 0.0 and feedback.combat_label.modulate.a < 1.0)
	feedback._process(0.4)
	assert(feedback.active_label == null and not feedback.combat_label.visible)
	assert(is_equal_approx(feedback.combat_label.modulate.a, 1.0))
	ui.world.player.combat.fight_round()
	assert(feedback.assault_label.visible)
	initial = feedback.assault_label.position
	feedback._process(0.8)
	assert(feedback.assault_label.position.y < initial.y and feedback.assault_label.modulate.a < 1.0)
	feedback._process(0.4)
	assert(feedback.active_label == null and not feedback.assault_label.visible)
	assert(ui.world.get_node("CanvasLayer/Control").get_child_count() == 7)
	await _dispose(ui)


func test_critical_replaces_stale_banners_and_survives_lethal_round_until_fade() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	var started: Array[StringName] = []
	feedback.announcement_started.connect(func(kind: StringName, _round_index: int) -> void: started.append(kind))
	combat.begin(MonsterCatalog.get_by_index(1), 1)
	combat.fight_round()
	helper._deliver(ui.player_dice_tray, [6, 6])
	assert(not feedback.critical_label.visible)
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(not combat.active and combat.outcome == "victory")
	assert(started == [&"combat", &"critical"] and feedback.current_round == 1)
	assert(feedback.critical_label.visible and not feedback.combat_label.visible and not feedback.assault_label.visible)
	var initial_y: float = feedback.critical_label.position.y
	feedback._process(0.8)
	assert(feedback.critical_label.position.y < initial_y and feedback.critical_label.modulate.a < 1.0)
	feedback._process(0.4)
	assert(not feedback.critical_label.visible and feedback.active_label == null)
	await _dispose(ui)


func test_draw_uses_equal_combat_totals_and_rises_and_fades() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	Game.character.base_bonus = 0
	combat.dragon_scent_active = true
	combat.resolve_round([1, 4], [2, 3])
	assert(feedback.draw_label.visible and feedback.current_round == 1)
	var y: float = feedback.draw_label.position.y
	feedback._process(0.8)
	assert(feedback.draw_label.position.y < y and feedback.draw_label.modulate.a < 1.0)
	feedback._process(0.4)
	assert(not feedback.draw_label.visible)
	Game.character.base_armor = 4
	combat.resolve_round([1, 2], [3, 4])
	assert(not feedback.draw_label.visible)
	await _dispose(ui)


func test_critical_draw_shows_both_banners_without_overlap() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	Game.character.base_bonus = 0
	combat.dragon_scent_active = true
	combat.resolve_round([2, 2], [3, 5])
	assert(feedback.critical_label.visible and not feedback.draw_label.visible)
	feedback._process(CombatAnnouncements.DURATION)
	assert(feedback.draw_label.visible and not feedback.critical_label.visible)
	await _dispose(ui)


func test_noncritical_and_cancelled_matching_dice_never_show_critical() -> void:
	var ui: DungeonUi = _fixture()
	var combat: CombatEncounter = ui.world.player.combat
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	combat.fight_round()
	helper._deliver(ui.player_dice_tray, [2, 2])
	ui.combat_dice_sequence.cancel()
	assert(not feedback.critical_label.visible)
	combat.fight_round()
	helper._deliver(ui.player_dice_tray, [1, 2])
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(not combat.last_round.critical and not feedback.critical_label.visible)
	await _dispose(ui)


func test_round_numbers_follow_actual_round_starts_not_results_or_extra_changes() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	ui.world.player.combat.fight_round()
	feedback._process(1.2)
	feedback._process(1.2)
	helper._deliver(ui.player_dice_tray, [4, 5])
	helper._deliver(ui.enemy_dice_tray, [2, 4])
	assert(ui.world.player.combat.round_number == 1 and ui.world.player.combat.active)
	assert(feedback.active_label == null)
	ui.world.player.combat.fight_round()
	assert(feedback.current_round == 2 and feedback.assault_label.text == "¡Asalto 2!")
	ui.world.player.combat.changed.emit()
	assert(feedback._pending.is_empty())
	await _dispose(ui)


func test_pause_freezes_motion_fade_and_the_intro_round_queue() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	ui.world.player.combat.fight_round()
	feedback._process(0.4)
	var position: Vector2 = feedback.combat_label.position
	var alpha: float = feedback.combat_label.modulate.a
	get_tree().paused = true
	feedback._process(10.0)
	assert(is_equal_approx(feedback.age, 0.4))
	assert(feedback.combat_label.position == position and feedback.combat_label.modulate.a == alpha)
	assert(feedback._pending == [1] and not feedback.assault_label.visible)
	get_tree().paused = false
	feedback._process(0.8)
	assert(feedback.current_round == 1 and feedback.assault_label.visible)
	await _dispose(ui)


func test_cancelling_a_roll_discards_queued_round_and_retry_announces_same_number() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	ui.world.player.combat.fight_round()
	ui.player_dice_tray.cancel_roll()
	assert(feedback._pending.is_empty())
	assert(feedback.combat_label.visible and not feedback.assault_label.visible)
	feedback._process(1.2)
	assert(feedback.active_label == null)
	ui.world.player.combat.fight_round()
	assert(feedback.assault_label.text == "¡Asalto 1!" and feedback.assault_label.visible)
	await _dispose(ui)


func test_end_clears_labels_and_reentering_starts_a_fresh_combat_intro() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	var generation: int = ui.world.player.combat.generation
	ui.world.player.combat.escape()
	assert(not ui.world.player.combat.active)
	assert(feedback.active_label == null and feedback._pending.is_empty())
	assert(not feedback.combat_label.visible and not feedback.assault_label.visible)
	ui.world.player.is_moving = false
	_begin(ui)
	assert(ui.world.player.combat.generation == generation + 1)
	assert(feedback.combat_label.visible and feedback.current_round == 0)
	await _dispose(ui)


func test_death_clears_intro_and_queued_round_even_while_paused() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	_begin(ui)
	ui.world.player.combat.fight_round()
	ui.world.player.combat.health = 0
	get_tree().paused = true
	feedback._process(0.0)
	assert(feedback.active_label == null and feedback._pending.is_empty())
	assert(not feedback.combat_label.visible and not feedback.assault_label.visible)
	await _dispose(ui)


func test_centering_respects_shared_overlay_high_dpi_scale_without_touching_health_feedback() -> void:
	var ui: DungeonUi = _fixture()
	var feedback: CombatAnnouncements = ui.world.combat_announcements
	var overlay: Control = ui.world.get_node("CanvasLayer/Control") as Control
	ui.world.health_feedback.set_display_scale(Vector2(2.5, 2.5))
	_begin(ui)
	var expected: Vector2 = ui.world.get_viewport().get_visible_rect().get_center()
	var actual: Vector2 = overlay.get_global_transform_with_canvas() * (feedback.combat_label.position + feedback.combat_label.size * 0.5)
	# Allow subpixel cancellation when centering a wide label in a tiny headless viewport.
	assert(actual.distance_to(expected) < 0.05)
	assert(overlay.scale == Vector2(2.5, 2.5))
	ui.world.health_feedback.set_display_scale(Vector2.ONE)
	feedback._process(0.0)
	actual = overlay.get_global_transform_with_canvas() * (feedback.combat_label.position + feedback.combat_label.size * 0.5)
	assert(actual.is_equal_approx(expected))
	assert(not ui.world.health_feedback.damage_label.visible and not ui.world.health_feedback.healing_label.visible)
	await _dispose(ui)
