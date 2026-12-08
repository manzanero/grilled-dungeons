class_name SorceressAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Hechicera", 6, 1)
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _target(ui: DungeonUi, opening: bool = false, distance: int = 1) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * distance)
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


func test_all_faces_and_attack_modes_use_one_real_die_without_bonus_critical_or_items() -> void:
	for opening: bool in [false, true]:
		for face: int in range(1, 7):
			var ui: DungeonUi = _fixture()
			var target: Cell = _target(ui, opening)
			Game.character.base_bonus = 40
			ui.world.player.combat.war_cry_armed = true
			ui.player_hud._on_character_pressed()
			assert(ui.player_dice_tray.busy and ui.player_dice_tray._count == 1)
			assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.SUM)
			assert(Game.character.sorceress_bolts_left == 3 and Game.character.inventory.is_empty())
			assert(not Game.can_change_equipment())
			helper._deliver(ui.player_dice_tray, [face])
			assert(target.monster_health == 12 - face and Game.character.sorceress_bolts_left == 2)
			assert(ui.player_dice_tray.last_values == [face])
			assert(ui.player_dice_tray.values_label.get_parsed_text() == "%d = %d" % [face, face])
			assert(ui.world.health_feedback.active.back().amount == face)
			assert(ui.world.player.combat.round_number == 0 and Game.character.base_bonus == 40)
			assert(Game.character.health == 7 and Game.character.equipment.is_empty())
			await _dispose(ui)


func test_range_one_to_three_in_every_cardinal_direction() -> void:
	var ui: DungeonUi = _fixture()
	for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		for distance: int in range(1, 4):
			var coordinates: Vector2i = ui.world.player.grid_position + direction * distance
			if not ui.world.level.cells.has(coordinates):
				continue
			var target: Cell = helper._monster(ui, coordinates)
			assert(ui.world.selection.select_cell(coordinates))
			assert(ui.world.ranged_attack.try_sorceress_bolt())
			ui.world.ranged_attack.cancel()
			target.monster = null
			target.room_content = RoomCatalog.RoomContent.EMPTY
	assert(Game.character.sorceress_bolts_left == 3)
	await _dispose(ui)


func test_missing_empty_diagonal_far_hidden_walls_and_blocked_path_do_not_spend() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	for offset: Vector2i in [Vector2i.LEFT, Vector2i(1, -1), Vector2i.UP * 4]:
		var target: Cell = ui.world.level.cells[ui.world.player.grid_position + offset]
		if offset != Vector2i.LEFT:
			helper._monster(ui, target.grid_position)
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(not ui.world.ranged_attack.try_sorceress_bolt())
	var target: Cell = _target(ui, false, 3)
	var middle: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	for mode: int in range(4):
		match mode:
			0: target.is_revealed = false
			1: middle.is_revealed = false
			2: middle.index = 2
			3: middle.monster = MonsterCatalog.get_by_index(2)
		assert(not ui.world.ranged_attack.try_sorceress_bolt())
		target.is_revealed = true
		middle.is_revealed = true
		middle.index = 4
		middle.monster = null
	assert(Game.character.sorceress_bolts_left == 3 and not ui.player_dice_tray.busy)
	assert((ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_cancel_failure_malformed_and_late_results_allow_retry_without_spending() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, opening)
		for mode: int in range(5):
			assert(ui.world.ranged_attack.try_sorceress_bolt())
			assert(not ui.world.ranged_attack.try_sorceress_bolt())
			match mode:
				0: ui.player_dice_tray.cancel_roll()
				1: ui.player_dice_tray._fail("Prueba")
				2: helper._deliver(ui.player_dice_tray, [])
				3: helper._deliver(ui.player_dice_tray, [0])
				4: helper._deliver(ui.player_dice_tray, [2, 3])
			assert(Game.character.sorceress_bolts_left == 3 and target.get_encounter_health() == 12)
			helper._deliver(ui.player_dice_tray, [6])
			assert(Game.character.sorceress_bolts_left == 3 and target.get_encounter_health() == 12)
			ui.world.player._process(100.0)
			assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_sorceress_bolt())
		helper._deliver(ui.player_dice_tray, [2])
		assert(Game.character.sorceress_bolts_left == 2 and target.monster_health == 10)
		await _dispose(ui)


func test_three_uses_persist_across_encounters_fourth_rejects_and_new_dungeon_refills() -> void:
	var ui: DungeonUi = _fixture()
	for use_index: int in range(3):
		_target(ui, true)
		assert(ui.world.ranged_attack.try_sorceress_bolt())
		helper._deliver(ui.player_dice_tray, [1])
		assert(Game.character.sorceress_bolts_left == 2 - use_index)
		assert(not ui.world.ranged_attack.try_sorceress_bolt()) # Cannot chain opening attacks.
		ui.world.player._process(100.0)
		ui.combat_dice_sequence.cancel()
		ui.world.player.combat.escape()
		ui.world.player._process(100.0)
		Game.refresh_stats()
	_target(ui, true)
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	assert(ui.world.ranged_attack.rejection_reason(RangedAttack.SORCERESS_BOLT, ui.world.player._encounter_cell).contains("tres descargas"))
	assert(Game.character.sorceress_bolts_left == 0 and not ui.player_dice_tray.busy)
	ui.world.player.combat.escape()
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD.instantiate() as World
	get_tree().root.add_child(world)
	assert(Game.character.sorceress_bolts_left == 3)
	world.free()
	await _dispose(ui)


func test_equipped_items_inventory_and_normal_bonus_are_preserved_after_opening() -> void:
	var ui: DungeonUi = _fixture()
	for item: int in [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.RUSTY_ARMOR]:
		assert(Game.add_object(item) and Game.equip_object(item))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var inventory: Array = Game.character.inventory.duplicate()
	_target(ui, true)
	assert(ui.world.ranged_attack.try_sorceress_bolt())
	assert(Game.character.equipment == equipment)
	helper._deliver(ui.player_dice_tray, [1])
	assert(Game.character.equipment == equipment and Game.character.inventory == inventory)
	ui.world.player._process(100.0)
	ui.world.ranged_attack._process(0.0)
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray._count == 2)
	assert(ui.player_dice_tray._result_bonuses == [4])
	helper._deliver(ui.player_dice_tray, [1, 2])
	helper._deliver(ui.enemy_dice_tray, [1, 2])
	assert(ui.world.player.combat.last_round.player_total == 7)
	assert(Game.character.sorceress_bolts_left == 2)
	assert(Game.character.equipment == equipment and Game.character.inventory == inventory)
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	await _dispose(ui)


func test_lethal_spell_grants_normal_rewards_and_equipment_heals_once() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		for item: int in [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.VAMPIRE_FANGS]:
			assert(Game.add_object(item))
			if item != ObjectCatalog.Objects.VAMPIRE_FANGS:
				assert(Game.equip_object(item))
		Game.character.health = 1
		var target: Cell = _target(ui, opening)
		target.monster_health = 2
		if opening:
			ui.world.construction.preview.monster.max_health = 2
		var equipment: Dictionary = Game.character.equipment.duplicate()
		assert(ui.world.ranged_attack.try_sorceress_bolt())
		helper._deliver(ui.player_dice_tray, [6])
		assert(target.get_encounter() == null and target.treasures_remaining == 2)
		assert(ui.world.level.metadata.monsters[7].killed == 1 and Game.character.health == 4)
		assert(ui.world.health_feedback.active[0].amount == 2)
		assert(Game.character.equipment == equipment and Game.character.sorceress_bolts_left == 2)
		helper._deliver(ui.player_dice_tray, [6])
		assert(Game.character.health == 4 and Game.character.sorceress_bolts_left == 2)
		assert(ui.world.level.metadata.monsters[7].killed == 1)
		await _dispose(ui)


func test_stale_enemy_health_archetype_position_or_pause_cancels_without_spending() -> void:
	for opening: bool in [false, true]:
		for mode: int in range(5):
			var ui: DungeonUi = _fixture()
			var target: Cell = _target(ui, opening)
			assert(ui.world.ranged_attack.try_sorceress_bolt())
			match mode:
				0: target.monster = MonsterCatalog.get_by_index(1) # Same name, different identity.
				1: target.monster_health = 9
				2: Game.character.archetype = 4
				3: ui.world.player.is_moving = true
				4: get_tree().paused = true
			helper._deliver(ui.player_dice_tray, [6])
			get_tree().paused = false
			assert(Game.character.sorceress_bolts_left == 3, "opening=%s mode=%d" % [str(opening), mode])
			assert(not ui.world.player.ranged_roll_pending and not ui.world.player.combat.opening_shot_used)
			await _dispose(ui)


func test_wrong_archetype_pending_flags_pause_and_busy_dice_reject() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui)
	for flag: String in ["is_moving", "is_building", "is_drawing_room", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "is_completed"]:
		ui.world.player.set(flag, true)
		assert(not ui.world.ranged_attack.try_sorceress_bolt(), "No rechazó: " + flag)
		ui.world.player.set(flag, false)
		assert(ui.world.selection.select_cell(ui.world.player.grid_position + Vector2i.UP))
	Game.character.health = 0
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	Game.character.health = 7
	get_tree().paused = true
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	get_tree().paused = false
	Game.character.archetype = 5
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	Game.character.archetype = 6
	assert(ui.player_dice_tray.request_roll(1))
	assert(not ui.world.ranged_attack.try_sorceress_bolt())
	ui.player_dice_tray.cancel_roll()
	assert(Game.character.sorceress_bolts_left == 3 and Game.character.inventory.is_empty())
	await _dispose(ui)


func test_survivor_travels_from_three_rooms_and_starts_only_normal_first_round() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui, false, 3)
	assert(ui.world.ranged_attack.try_sorceress_bolt())
	helper._deliver(ui.player_dice_tray, [2])
	await helper._finish_approach(ui)
	assert(ui.world.player.combat.active and ui.world.player.combat.opening_shot_used)
	assert(ui.world.player.combat.enemy_health == 10 and ui.world.player.combat.round_pending)
	assert(Game.character.sorceress_bolts_left == 2 and not ui.world.ranged_attack.try_sorceress_bolt())
	helper._deliver(ui.player_dice_tray, [1, 2])
	helper._deliver(ui.enemy_dice_tray, [1, 2])
	assert(ui.world.player.combat.round_number == 1 and Game.character.sorceress_bolts_left == 2)
	await _dispose(ui)


func test_reentrant_damage_callback_cannot_resolve_or_spend_twice() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, opening)
		var callback: Callable = func(_amount: int) -> void:
			assert(Game.character.sorceress_bolts_left == 2)
			assert(not ui.world.ranged_attack.try_sorceress_bolt())
			helper._deliver(ui.player_dice_tray, [5])
		ui.world.ranged_attack.enemy_damaged.connect(func(_cell: Cell, amount: int) -> void: callback.call(amount))
		assert(ui.world.ranged_attack.try_sorceress_bolt())
		helper._deliver(ui.player_dice_tray, [2])
		assert(Game.character.sorceress_bolts_left == 2 and target.monster_health == 10)
		await _dispose(ui)


func test_bow_and_bolt_share_single_opening_window_without_extra_ability_charge() -> void:
	for bow_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		_target(ui, true)
		assert(Game.add_object(ObjectCatalog.Objects.BOW))
		if bow_first:
			assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		else:
			assert(ui.world.ranged_attack.try_sorceress_bolt())
		helper._deliver(ui.player_dice_tray, [1])
		assert(not ui.world.ranged_attack.try_sorceress_bolt())
		assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		assert(Game.character.sorceress_bolts_left == (3 if bow_first else 2))
		await _dispose(ui)


func test_long_press_explains_without_roll_or_spending_and_queries_are_silent() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui)
	var log_count: int = ui.logs_container.get_child_count()
	assert(ui.world.ranged_attack.can_use(RangedAttack.SORCERESS_BOLT, ui.world.selection.selected_cell))
	assert(ui.logs_container.get_child_count() == log_count)
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
	assert(Game.character.sorceress_bolts_left == 3 and not ui.player_dice_tray.busy)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)
