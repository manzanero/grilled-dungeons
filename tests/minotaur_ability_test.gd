class_name MinotaurAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Minotauro", 10, 1)
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _target(ui: DungeonUi, opening: bool = false) -> Cell:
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


func test_every_face_from_center_and_preview_is_one_die_without_bonuses_or_criticals() -> void:
	for opening: bool in [false, true]:
		for face: int in range(1, 7):
			var ui: DungeonUi = _fixture()
			var target: Cell = _target(ui, opening)
			Game.character.base_bonus = 40
			ui.world.player.combat.war_cry_armed = true
			ui.player_hud._on_character_pressed()
			assert(ui.player_dice_tray.busy and ui.player_dice_tray._count == 1)
			assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.SUM)
			assert(not Game.can_change_equipment())
			helper._deliver(ui.player_dice_tray, [face])
			assert(target.monster_health == 12 - face)
			assert(ui.player_dice_tray.values_label.get_parsed_text() == "%d = %d" % [face, face])
			assert(ui.world.health_feedback.active.back().amount == face)
			assert(ui.world.player.combat.round_number == 0 and Game.character.health == 12)
			assert(Game.character.inventory.is_empty() and Game.character.equipment.is_empty())
			await _dispose(ui)


func test_only_cardinal_adjacent_targets_are_allowed_and_queries_are_silent() -> void:
	var ui: DungeonUi = _fixture()
	var count: int = ui.logs_container.get_child_count()
	for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		for distance: int in range(1, 4):
			var coordinates: Vector2i = ui.world.player.grid_position + direction * distance
			if not ui.world.level.cells.has(coordinates):
				continue
			var target: Cell = helper._monster(ui, coordinates)
			assert(ui.world.ranged_attack.can_use(RangedAttack.MINOTAUR_CHARGE, target) == (distance == 1))
			target.monster = null
	assert(ui.logs_container.get_child_count() == count)
	assert(not Game.character.has("minotaur_charge_used"))
	await _dispose(ui)


func test_missing_empty_diagonal_hidden_and_closed_wall_targets_do_not_spend() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	for offset: Vector2i in [Vector2i.LEFT, Vector2i(1, -1), Vector2i.UP * 2]:
		var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + offset]
		if offset != Vector2i.LEFT:
			helper._monster(ui, cell.grid_position)
		assert(ui.world.selection.select_cell(cell.grid_position))
		assert(not ui.world.ranged_attack.try_minotaur_charge())
	var target: Cell = _target(ui)
	target.is_revealed = false
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	target.is_revealed = true
	ui.world.player.current_cell.index = 1
	ui.world.player.current_cell.quarter_rotation = 1
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	ui.world.player.current_cell.index = 4
	target.index = 1
	target.quarter_rotation = 3
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	assert(not ui.player_dice_tray.busy)
	assert((ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_cancel_failure_invalid_and_late_results_never_spend_charge() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, opening)
		for mode: int in range(5):
			assert(ui.world.ranged_attack.try_minotaur_charge())
			assert(not ui.world.ranged_attack.try_minotaur_charge())
			match mode:
				0: ui.player_dice_tray.cancel_roll()
				1: ui.player_dice_tray._fail("Prueba")
				2: helper._deliver(ui.player_dice_tray, [])
				3: helper._deliver(ui.player_dice_tray, [0])
				4: helper._deliver(ui.player_dice_tray, [2, 3])
			assert(target.get_encounter_health() == 12)
			helper._deliver(ui.player_dice_tray, [6])
			assert(target.get_encounter_health() == 12)
			ui.world.player._process(100.0)
			assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [2])
		assert(target.monster_health == 10)
		await _dispose(ui)


func test_stale_identity_health_archetype_position_or_pause_does_not_spend() -> void:
	for opening: bool in [false, true]:
		for mode: int in range(5):
			var ui: DungeonUi = _fixture()
			var target: Cell = _target(ui, opening)
			assert(ui.world.ranged_attack.try_minotaur_charge())
			match mode:
				0: target.monster = MonsterCatalog.get_by_index(1)
				1: target.monster_health = 9
				2: Game.character.archetype = 4
				3: ui.world.player.is_moving = true
				4: get_tree().paused = true
			helper._deliver(ui.player_dice_tray, [6])
			get_tree().paused = false
			assert(not ui.world.player.ranged_roll_pending and not ui.world.player.combat.opening_shot_used)
			await _dispose(ui)


func test_equipment_preserved_and_survivor_automatically_starts_normal_round() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.RUSTY_ARMOR]:
		assert(Game.add_object(index) and Game.equip_object(index))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var inventory: Array = Game.character.inventory.duplicate()
	_target(ui, true)
	assert(ui.world.ranged_attack.try_minotaur_charge())
	helper._deliver(ui.player_dice_tray, [1])
	assert(Game.character.equipment == equipment and Game.character.inventory == inventory)
	ui.world.player._process(100.0)
	ui.world.ranged_attack._process(0.0)
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray._count == 2)
	assert(ui.player_dice_tray._result_bonuses == [4])
	helper._deliver(ui.player_dice_tray, [1, 2])
	helper._deliver(ui.enemy_dice_tray, [1, 2])
	assert(ui.world.player.combat.last_round.player_total == 7)
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	await _dispose(ui)


func test_lethal_hit_awards_normal_loot_kill_and_healing_only_once() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		for index: int in [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.VAMPIRE_FANGS]:
			assert(Game.add_object(index))
			if index != ObjectCatalog.Objects.VAMPIRE_FANGS:
				assert(Game.equip_object(index))
		Game.character.health = 1
		var target: Cell = _target(ui, opening)
		target.monster_health = 2
		if opening:
			ui.world.construction.preview.monster.max_health = 2
		assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [6])
		assert(target.get_encounter() == null and target.treasures_remaining == 2)
		assert(ui.world.level.metadata.monsters[7].killed == 1 and Game.character.health == 4)
		assert(ui.world.health_feedback.active[0].amount == 2)
		helper._deliver(ui.player_dice_tray, [6])
		assert(Game.character.health == 4 and ui.world.level.metadata.monsters[7].killed == 1)
		await _dispose(ui)


func test_charge_and_bow_share_single_opening_in_both_orders() -> void:
	for bow_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.BOW))
		_target(ui, true)
		if bow_first:
			assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		else:
			assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [1])
		assert(not ui.world.ranged_attack.try_minotaur_charge())
		assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
		ui.world.player._process(100.0)
		assert(ui.world.player.combat.opening_shot_used)
		await _dispose(ui)


func test_unlimited_reuse_on_new_encounters_and_new_world_has_no_dungeon_quota() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.health = 100
	Game.character.max_health = 100
	for attempt: int in range(5):
		_target(ui, true)
		assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [1])
		assert(not ui.world.ranged_attack.try_minotaur_charge())
		ui.world.player._process(100.0)
		ui.combat_dice_sequence.cancel()
		ui.world.player.combat.escape()
		ui.world.player._process(100.0)
		Game.refresh_stats()
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD.instantiate() as World
	get_tree().root.add_child(world)
	assert(not Game.character.has("minotaur_charge_used"))
	world.free()
	await _dispose(ui)


func test_exit_dragon_allows_charge_from_center_but_rejects_it_in_combat() -> void:
	for opening: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
		target.is_exit = true
		target.monster = null
		Game.character.has_ring = true
		var health: int = target.get_encounter_health()
		if opening:
			assert(ui.world.player.move_to_adjacent(Vector2i.UP))
			ui.world.player._process(100.0)
			assert(ui.world.player.is_fighting_dragon())
			assert(not ui.world.ranged_attack.try_minotaur_charge())
			assert(target.get_encounter_health() == health)
			await _dispose(ui)
			continue
		else:
			assert(ui.world.selection.select_cell(target.grid_position))
		assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [6])
		assert(target.get_encounter_health() == health - 6)
		assert(not target.dragon_cleared)
		await _dispose(ui)


func test_damage_callback_cannot_reenter_or_commit_charge_twice() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui)
	var hits: Array[int] = []
	ui.world.ranged_attack.enemy_damaged.connect(func(_cell: Cell, amount: int) -> void:
		hits.append(amount)
		assert(not ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [6])
	)
	assert(ui.world.ranged_attack.try_minotaur_charge())
	helper._deliver(ui.player_dice_tray, [2])
	assert(hits == [2] and target.monster_health == 10)
	await _dispose(ui)


func test_log_observer_cannot_chain_another_charge_before_survivor_encounter_starts() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui)
	var attempted: Array[bool] = [false]
	var observer: Callable = func(_level: int, message: String) -> void:
		if attempted[0] or not message.contains("Embestida resuelta."):
			return
		attempted[0] = true
		assert(not ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [6])
	Game.events.log_added.connect(observer)
	assert(ui.world.ranged_attack.try_minotaur_charge())
	helper._deliver(ui.player_dice_tray, [2])
	Game.events.log_added.disconnect(observer)
	assert(attempted[0] and target.monster_health == 10)
	await _dispose(ui)


func test_hold_only_inspects_and_descriptor_is_not_inventory_loot_or_a_spell() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui)
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible and not ui.player_dice_tray.busy)
	assert(not ui.world.player.combat.opening_shot_used)
	assert(not ui.world.ranged_attack._attack_definition(RangedAttack.MINOTAUR_CHARGE).is_magic)
	assert(RangedAttack.MINOTAUR_CHARGE not in ObjectCatalog.object_data)
	assert(RangedAttack.MINOTAUR_CHARGE not in ObjectCatalog.object_matrix.values())
	await _dispose(ui)


func test_wrong_archetype_pending_actions_pause_and_busy_dice_reject() -> void:
	var ui: DungeonUi = _fixture()
	_target(ui)
	for flag: String in ["is_moving", "is_building", "is_drawing_room", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "is_completed"]:
		ui.world.player.set(flag, true)
		assert(not ui.world.ranged_attack.try_minotaur_charge())
		ui.world.player.set(flag, false)
		assert(ui.world.selection.select_cell(ui.world.player.grid_position + Vector2i.UP))
	get_tree().paused = true
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	get_tree().paused = false
	Game.character.archetype = 6
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	Game.character.archetype = 10
	assert(ui.player_dice_tray.request_roll(1))
	assert(not ui.world.ranged_attack.try_minotaur_charge())
	ui.player_dice_tray.cancel_roll()
	assert(not ui.world.player.combat.opening_shot_used)
	await _dispose(ui)
