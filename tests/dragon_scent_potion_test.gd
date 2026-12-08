class_name DragonScentPotionTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const POTION = ObjectCatalog.Objects.DRAGON_SCENT_POTION
var _helper: RangedAttackTest


func _fixture(owned: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	if owned:
		assert(Game.add_object(POTION))
	return ui


func _begin(ui: DungeonUi, bonus: int = 4) -> void:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 99, 2, bonus, MonsterCatalog.get_by_index(1).texture_path)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and Game.can_change_equipment())


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	ui.world.player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func test_inventory_activation_requires_combat_and_consumes_one_without_changing_definition() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.drink_dragon_scent_potion())
	assert(POTION in Game.character.inventory)
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	var original: MonsterCatalog.MonsterDefinition = combat.enemy
	var card: ObjectCard = ui.player_hud._inventory_cards[0]
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(POTION not in Game.character.inventory and combat.dragon_scent_active)
	assert(combat.enemy_bonus == 0 and combat.enemy.bonus == 4 and combat.enemy == original)
	assert(combat.health == 99 and combat.enemy_health == 99 and combat.enemy.dice == 2)
	assert(combat.round_number == 0 and not combat.round_pending)
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(ui.room_hud.bonus_label.text == "0" and Game.character.equipment.is_empty())
	assert(not ui.world.player.drink_dragon_scent_potion())
	assert(combat.dragon_scent_active and combat.enemy_bonus == 0)
	await _dispose(ui)


func test_missing_potion_and_nonpositive_enemy_bonus_never_spend_or_activate() -> void:
	var ui: DungeonUi = _fixture(false)
	_begin(ui)
	assert(not ui.world.player.drink_dragon_scent_potion())
	assert(not ui.world.player.combat.dragon_scent_active and ui.world.player.combat.enemy_bonus == 4)
	await _dispose(ui)
	for bonus: int in [0, -2]:
		ui = _fixture()
		_begin(ui, bonus)
		assert(not ui.world.player.drink_dragon_scent_potion())
		assert(Game.character.inventory.count(POTION) == 1)
		assert(not ui.world.player.combat.dragon_scent_active)
		assert(ui.world.player.combat.enemy_bonus == bonus)
		await _dispose(ui)


func test_between_rounds_preserves_history_and_next_real_roll_uses_zero_everywhere() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	_round(ui, [5, 5], [1, 1])
	var combat: CombatEncounter = ui.world.player.combat
	var history: Dictionary = combat.last_round.duplicate(true)
	var summary: String = combat.roll_summary
	var position: Vector3 = ui.world.player.global_position
	assert(combat.enemy_health == 85 and combat.health == 99)
	assert(ui.world.player.drink_dragon_scent_potion())
	assert(combat.last_round == history and combat.roll_summary == summary)
	assert(combat.enemy_health == 85 and ui.world.player.global_position == position)
	assert(ui.enemy_dice_tray.last_values == [1, 1])
	assert(ui.room_hud.bonus_label.text == "0")
	_round(ui, [3, 3], [3, 3])
	assert(combat.last_round.enemy_bonus == 0 and combat.last_round.monster_total == 6)
	assert(combat.last_round.player_total == 12 and combat.health == 99 and combat.enemy_health == 79)
	assert(combat.last_round.monster_dice == [3, 3] and combat.enemy.dice == 2)
	assert(combat.enemy.bonus == 4 and combat.round_number == 2)
	assert(ui.enemy_dice_tray._result_bonuses == [0])
	assert(ui.enemy_dice_tray.values_label.get_parsed_text().contains("3 + 3 + 0 = 6"))
	assert(combat.roll_summary.contains("[3, 3] + 0 = 6"))
	assert(combat.projected_damage_to_player([1, 1], [6, 6]) == 8)
	await _dispose(ui)


func test_cancelled_round_keeps_effect_but_escape_and_reentry_restore_original_bonus() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	var definition: MonsterCatalog.MonsterDefinition = combat.enemy
	assert(ui.world.player.drink_dragon_scent_potion())
	combat.fight_round()
	ui.combat_dice_sequence.cancel()
	assert(combat.dragon_scent_active and combat.enemy_bonus == 0)
	assert(POTION not in Game.character.inventory)
	_round(ui, [1, 1], [6, 6])
	assert(combat.health == 91 and combat.enemy_bonus == 0)
	combat.escape()
	assert(not combat.dragon_scent_active and combat.enemy_bonus == 4 and definition.bonus == 4)
	combat.begin(definition)
	assert(combat.active and not combat.dragon_scent_active and combat.enemy_bonus == 4)
	await _dispose(ui)


func test_all_combat_endings_reset_effect_before_observers_without_refunding() -> void:
	for ending: String in ["victory", "escape", "defeat", "rescued"]:
		var ui: DungeonUi = _fixture()
		if ending == "rescued":
			assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		_begin(ui)
		var combat: CombatEncounter = ui.world.player.combat
		assert(ui.world.player.drink_dragon_scent_potion())
		var bonuses: Array[int] = []
		var effects: Array[bool] = []
		combat.finished.connect(func(_outcome: String) -> void:
			bonuses.append(combat.enemy_bonus)
			effects.append(combat.dragon_scent_active)
		)
		if ending == "escape":
			combat.escape()
		elif ending == "victory":
			Game.character.base_bonus = 100
			combat.resolve_round([6, 6], [1, 1])
		else:
			combat.health = 1
			Game.character.base_bonus = -100
			combat.resolve_round([1, 1], [6, 6])
		assert(combat.outcome == ending and not combat.active)
		assert(not combat.dragon_scent_active and combat.enemy_bonus == 4)
		assert(bonuses == [4] and effects == [false])
		assert(POTION not in Game.character.inventory and combat.enemy.bonus == 4)
		await _dispose(ui)


func test_pending_actions_pause_movement_dice_and_protection_choices_cannot_spend() -> void:
	for mode: int in range(19):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var player: Player = ui.world.player
		match mode:
			0: player.is_moving = true
			1: player._approaching_encounter = true
			2: player.monster_travel_pending = true
			3: player.trap_roll_pending = true
			4: player.chest_roll_pending = true
			5: player.ranged_roll_pending = true
			6: player.is_building = true
			7: player.is_drawing_room = true
			8: player.is_completed = true
			9: player.combat.health = 0
			10: get_tree().paused = true
			11: assert(ui.player_dice_tray.request_roll(2))
			12: assert(ui.enemy_dice_tray.request_roll(2))
			13: player.combat.healing_roll_pending = true
			14: player.combat.fight_round()
			15:
				player.combat.health = 40
				assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
				assert(player.health_potion.try_use())
			16, 17, 18:
				var protection: int = ObjectCatalog.Objects.LUCK_PENDAT
				if mode == 17:
					protection = ObjectCatalog.Objects.WITCH_DICE
				elif mode == 18:
					protection = ObjectCatalog.Objects.DRAGON_SONG
				assert(Game.add_object(protection))
				_round(ui, [1, 1], [6, 6])
				assert(ui.damage_choice.pending)
		assert(not player.drink_dragon_scent_potion())
		assert(Game.character.inventory.count(POTION) == 1 and not player.combat.dragon_scent_active)
		assert(player.combat.enemy_bonus == 4)
		get_tree().paused = false
		await _dispose(ui)


func test_strength_and_health_potions_coexist_in_either_activation_order() -> void:
	for scent_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION))
		assert(Game.add_object(ObjectCatalog.Objects.HEALTH_POTION))
		_begin(ui)
		var player: Player = ui.world.player
		player.combat.health = 40
		if scent_first:
			assert(player.drink_dragon_scent_potion())
		assert(player.drink_strength_potion())
		if not scent_first:
			assert(player.drink_dragon_scent_potion())
		assert(player.health_potion.try_use())
		assert(ui.player_dice_tray._count == 2)
		_helper._deliver(ui.player_dice_tray, [2, 3])
		assert(player.combat.health == 45)
		_round(ui, [1, 2, 3], [6, 6])
		assert(player.combat.health == 39 and player.combat.player_dice_count == 3)
		assert(player.combat.enemy_bonus == 0 and player.combat.enemy.bonus == 4)
		assert(player.combat.last_round.player_total == 6 and player.combat.last_round.monster_total == 12)
		assert(Game.character.inventory.is_empty())
		await _dispose(ui)


func test_pendant_witch_and_song_use_zero_bonus_without_changing_physical_dice() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]:
		assert(Game.add_object(index))
	_begin(ui, 8)
	assert(ui.world.player.drink_dragon_scent_potion())
	_round(ui, [1, 5], [6, 6])
	assert(ui.damage_choice.dialog_text.contains("Perderás 6 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.player_dice_tray, [6, 5])
	await get_tree().create_timer(0.04).timeout
	assert(ui.damage_choice.dialog_text.contains("Perderás 1 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.enemy_dice_tray, [6, 6])
	await get_tree().create_timer(0.04).timeout
	assert(ui.damage_choice.options == [ObjectCatalog.Objects.DRAGON_SONG])
	ui.damage_choice.choose(ObjectCatalog.Objects.DRAGON_SONG)
	await get_tree().create_timer(0.04).timeout
	var result: Dictionary = ui.world.player.combat.last_round
	assert(result.player_dice == [6, 5] and result.monster_dice == [6, 6])
	assert(result.enemy_bonus == 0 and result.monster_total == 12 and result.prevented_damage == 1)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.enemy.bonus == 8)
	assert(ui.enemy_dice_tray._result_bonuses == [0])
	await _dispose(ui)


func test_removed_bonus_can_prevent_protection_prompt_without_spending_protections() -> void:
	var ui: DungeonUi = _fixture()
	var protections: Array[int] = [ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]
	for index: int in protections:
		assert(Game.add_object(index))
	_begin(ui)
	assert(ui.world.player.drink_dragon_scent_potion())
	_round(ui, [3, 3], [3, 3])
	assert(not ui.damage_choice.pending and not ui.combat_dice_sequence.busy)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 1)
	for index: int in protections:
		assert(index in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
