class_name WarCryCriticalTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD_SCENE: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Guerrera", 5, 1)
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián", 500, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(100.0)
	return target


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	ui.world.player.combat.fight_round()
	helper._deliver(ui.player_dice_tray, blue)
	helper._deliver(ui.enemy_dice_tray, red)


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_all_player_enemy_pairs_projections_resolution_and_stacking_agree() -> void:
	Game.create_character("Guerrera", 5, 1)
	Game.character.base_bonus = 7
	Game.character.armor = 3
	var combat: CombatEncounter = CombatEncounter.new()
	add_child(combat)
	combat.begin(MonsterCatalog.MonsterDefinition.new("Guardián", 100000, 2, 2, ""))
	for cry: bool in [false, true]:
		for first: int in range(1, 7):
			for second: int in range(1, 7):
				for red_first: int in range(1, 7):
					for red_second: int in range(1, 7):
						combat.health = 100000
						combat.enemy_health = 100000
						combat.war_cry_armed = cry
						var multiplier: int = (2 if first == second else 1) * (2 if cry else 1)
						var expected: int = (first + second) * multiplier + 7
						var red_total: int = red_first + red_second + 2
						var damage: int = maxi(0, red_total - expected - 3)
						assert(combat.projected_damage_to_player([first, second], [red_first, red_second]) == damage)
						combat.resolve_round([first, second], [red_first, red_second])
						assert(combat.last_round.player_total == expected and combat.last_round.monster_total == red_total)
						assert(combat.last_round.critical == (first == second) and combat.last_round.war_cry == cry)
						assert(combat.last_round.dice_multiplier == multiplier and combat.last_round.player_bonus == 7)
						assert(combat.health == 100000 - damage and not combat.war_cry_armed)
	combat.free()


func test_critical_requires_every_valid_die_and_at_least_two_dice() -> void:
	assert(not CombatEncounter.is_critical([]) and not CombatEncounter.is_critical([6]))
	assert(not CombatEncounter.is_critical([0, 0]) and not CombatEncounter.is_critical([7, 7]))
	for count: int in range(2, 10):
		var values: Array[int] = []
		values.resize(count)
		values.fill(3)
		assert(CombatEncounter.is_critical(values))
		values[count - 1] = 4
		assert(not CombatEncounter.is_critical(values))


func test_portrait_arms_once_then_only_next_resolved_round_is_doubled() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.player_hud._on_character_pressed()
	assert(ui.world.player.combat.war_cry_armed and bool(Game.character.war_cry_used))
	assert(not ui.player_dice_tray.busy and not ui.world.player.combat.round_pending)
	assert(not ui.world.player.use_war_cry())
	_round(ui, [2, 3], [1, 2])
	assert(ui.world.player.combat.last_round.player_total == 12)
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "(2 + 3) × 2 + 2 = 12")
	assert(ui.world.player.combat.last_round.war_cry and not ui.world.player.combat.last_round.critical)
	assert(not ui.world.player.combat.war_cry_armed)
	_round(ui, [2, 3], [1, 2])
	assert(ui.world.player.combat.last_round.player_total == 7 and not ui.world.player.combat.last_round.war_cry)
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "2 + 3 + 2 = 7")
	assert(not ui.world.player.use_war_cry())
	await _dispose(ui)


func test_critical_and_cry_multiply_only_dice_and_keep_monster_formula_ordinary() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(ui.world.player.use_war_cry())
	_round(ui, [3, 3], [6, 6])
	var result: Dictionary = ui.world.player.combat.last_round
	assert(result.player_roll == 6 and result.player_bonus == 2 and result.player_total == 26)
	assert(result.critical and result.war_cry and result.dice_multiplier == 4)
	assert(result.monster_total == 14 and result.damage_to_monster == 12)
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "(3 + 3) × 4 + 2 = 26")
	assert(ui.enemy_dice_tray.values_label.get_parsed_text() == "6 + 6 + 2 = 14")
	assert(ui.world.player.combat.roll_summary.contains("× 4 + Bonus 2 = 26"))
	assert(ui.world.player.combat.summary.contains("crítico") and ui.world.player.combat.summary.contains("Grito de guerra"))
	await _dispose(ui)


func test_all_characters_have_criticals_and_bear_and_strength_must_also_match() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.archetype = 0
	_begin(ui)
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION))
	assert(ui.world.player.drink_strength_potion())
	assert(ui.world.player.combat.player_dice_count == 4)
	_round(ui, [2, 2, 2, 3], [1, 2])
	assert(not ui.world.player.combat.last_round.critical and ui.world.player.combat.last_round.player_total == 11)
	_round(ui, [2, 2, 2, 2], [1, 2])
	assert(ui.world.player.combat.last_round.critical and ui.world.player.combat.last_round.player_total == 18)
	await _dispose(ui)


func test_cancel_failure_and_invalid_results_preserve_prepared_cry_for_retry() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(ui.world.player.use_war_cry())
	for failure: int in range(3):
		ui.world.player.combat.fight_round()
		match failure:
			0: ui.combat_dice_sequence.cancel()
			1: ui.player_dice_tray._fail("Prueba")
			2: helper._deliver(ui.player_dice_tray, [0, 1])
		assert(ui.world.player.combat.war_cry_armed and bool(Game.character.war_cry_used))
		assert(ui.world.player.combat.round_number == 0)
	_round(ui, [1, 2], [1, 2])
	assert(ui.world.player.combat.last_round.war_cry and ui.world.player.combat.last_round.player_total == 8)
	await _dispose(ui)


func test_rejected_ranged_spell_keeps_cry_armed_until_normal_round() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(ui.world.player.use_war_cry())
	assert(Game.add_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(not ui.player_dice_tray.busy and Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(ui.world.player.combat.enemy_health == 500 and ui.world.player.combat.war_cry_armed)
	_round(ui, [1, 2], [1, 2])
	assert(ui.world.player.combat.last_round.player_total == 8 and not ui.world.player.combat.war_cry_armed)
	await _dispose(ui)


func test_idle_wrong_character_pause_and_pending_actions_reject_without_spending() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.use_war_cry() and not bool(Game.character.war_cry_used))
	_begin(ui)
	for flag: String in ["is_moving", "is_building", "is_drawing_room", "monster_travel_pending", "ranged_roll_pending", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "is_completed", "escape_confirmation_pending"]:
		ui.world.player.set(flag, true)
		assert(not ui.world.player.use_war_cry())
		ui.world.player.set(flag, false)
	get_tree().paused = true
	assert(not ui.world.player.use_war_cry())
	get_tree().paused = false
	Game.character.archetype = 4
	assert(not ui.world.player.use_war_cry())
	Game.character.archetype = 5
	ui.world.player.combat.fight_round()
	assert(not ui.world.player.use_war_cry())
	ui.combat_dice_sequence.cancel()
	assert(not bool(Game.character.war_cry_used) and (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_end_clears_preparation_without_refunding_dungeon_use_and_new_dungeon_resets() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	assert(ui.world.player.use_war_cry())
	ui.world.player.combat.escape()
	assert(not ui.world.player.combat.war_cry_armed and bool(Game.character.war_cry_used))
	ui.world.player._process(100.0)
	_begin(ui)
	assert(not ui.world.player.use_war_cry())
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(world)
	assert(not bool(Game.character.war_cry_used) and not world.player.combat.war_cry_armed)
	world.free()
	await _dispose(ui)


func test_between_rounds_cry_fury_strength_and_bear_keep_bonuses_and_history_separate() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	_round(ui, [2, 3], [1, 2])
	var history: Dictionary = ui.world.player.combat.last_round.duplicate(true)
	assert(Game.add_object(ObjectCatalog.Objects.FURY_POTION))
	assert(ui.world.player.drink_fury_potion())
	assert(Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION))
	assert(ui.world.player.drink_strength_potion())
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(ui.world.player.use_war_cry())
	assert(ui.world.player.combat.last_round == history and ui.world.player.combat.player_dice_count == 4)
	_round(ui, [2, 2, 2, 2], [6, 6])
	assert(ui.world.player.combat.last_round.player_roll == 8 and ui.world.player.combat.last_round.player_bonus == 6)
	assert(ui.world.player.combat.last_round.player_total == 38 and ui.world.player.combat.enemy_health == 474)
	assert(ui.world.player.combat.last_round.critical and ui.world.player.combat.last_round.war_cry)
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "(2 + 2 + 2 + 2)\n× 4 + 6 = 38")
	await _dispose(ui)


func test_pendant_can_create_critical_and_removes_protection_prompt_with_or_without_cry() -> void:
	for cry: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		_begin(ui)
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
		assert(Game.add_object(ObjectCatalog.Objects.DRAGON_SONG))
		if cry:
			assert(ui.world.player.use_war_cry())
		_round(ui, [1, 3], [6, 6])
		assert(ui.damage_choice.pending and ui.world.player.combat.round_number == 0)
		ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
		await get_tree().create_timer(0.04).timeout
		helper._deliver(ui.player_dice_tray, [3, 3])
		await get_tree().create_timer(0.04).timeout
		assert(ui.world.player.combat.last_round.critical and ui.world.player.combat.last_round.war_cry == cry)
		assert(ui.world.player.combat.last_round.player_total == (26 if cry else 14))
		assert(ui.world.player.combat.last_round.damage_to_player == 0 and not ui.damage_choice.pending)
		assert(not ui.world.player.combat.war_cry_armed and Game.has_object(ObjectCatalog.Objects.DRAGON_SONG))
		assert(ui.player_dice_tray.last_values == [3, 3])
		await _dispose(ui)


func test_pendant_can_break_critical_and_song_blocks_recomputed_cry_damage() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.world.player.combat.enemy.bonus = 10
	assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	assert(Game.add_object(ObjectCatalog.Objects.DRAGON_SONG))
	assert(ui.world.player.use_war_cry())
	_round(ui, [2, 2], [6, 6])
	assert(ui.damage_choice.dialog_text.contains("Perderás 4 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.04).timeout
	helper._deliver(ui.player_dice_tray, [5, 2])
	await get_tree().create_timer(0.04).timeout
	assert(ui.damage_choice.dialog_text.contains("Perderás 6 de vida"))
	assert(ui.world.player.combat.war_cry_armed and ui.world.player.combat.round_number == 0)
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "(5 + 2) × 2 + 2 = 16")
	ui.damage_choice.choose(ObjectCatalog.Objects.DRAGON_SONG)
	await get_tree().create_timer(0.04).timeout
	assert(ui.world.player.combat.last_round.prevented_damage == 6 and ui.world.player.combat.last_round.damage_to_player == 0)
	assert(not ui.world.player.combat.last_round.critical and ui.world.player.combat.last_round.war_cry)
	assert(not ui.world.player.combat.war_cry_armed and not Game.has_object(ObjectCatalog.Objects.DRAGON_SONG))
	await _dispose(ui)


func test_long_press_only_explains_and_never_prepares_or_spends() -> void:
	var ui: DungeonUi = _fixture()
	assert(ui.player_hud.archetype_label.text == "Guerrera humana")
	assert((ui.player_hud.get_node("%AbilityLabel") as Label).text == "Grito de guerra")
	_begin(ui)
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	var details: ArchetypeAbilityDetails = ui.player_hud.ability_details
	assert(details.archetype_name.text == "Grito de guerra")
	assert(details.description.text == Game.character.ability and not details.description.text.begins_with("Grito de guerra"))
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text == str(Game.character.ability))
	assert(not bool(Game.character.war_cry_used) and not ui.world.player.combat.war_cry_armed)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)
