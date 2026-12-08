class_name FuryPotionTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const POTION = ObjectCatalog.Objects.FURY_POTION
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


func _begin(ui: DungeonUi) -> void:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 99, 2, 4, MonsterCatalog.get_by_index(1).texture_path)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and Game.can_change_equipment())


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	ui.world.player.combat.fight_round()
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func test_inventory_activation_consumes_once_adds_four_and_never_mutates_equipment_stats() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.drink_fury_potion() and POTION in Game.character.inventory)
	assert(not Game.add_object(POTION))
	_begin(ui)
	var combat: CombatEncounter = ui.world.player.combat
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var card: ObjectCard = ui.player_hud._inventory_cards[0]
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(combat.fury_active and combat.player_bonus == 4 and POTION not in Game.character.inventory)
	assert(combat.player_dice_count == 2 and combat.enemy_health == 99 and combat.health == 99)
	assert(Game.character.base_bonus == 0 and Game.character.bonus == 0 and Game.character.temp_bonus == 0)
	assert(Game.character.equipment == equipment and ui.player_hud.bonus_label.text == "4")
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(not ui.world.player.drink_fury_potion())
	assert(Game.add_object(POTION))
	assert(not ui.world.player.drink_fury_potion())
	assert(combat.player_bonus == 4 and POTION in Game.character.inventory)
	await _dispose(ui)


func test_missing_potion_does_not_activate() -> void:
	var ui: DungeonUi = _fixture(false)
	_begin(ui)
	assert(not ui.world.player.drink_fury_potion())
	assert(not ui.world.player.combat.fury_active and ui.world.player.combat.player_bonus == 0)
	await _dispose(ui)


func test_between_rounds_history_dice_totals_damage_and_equipment_use_same_bonus() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	_round(ui, [5, 5], [1, 1])
	var combat: CombatEncounter = ui.world.player.combat
	var history: Dictionary = combat.last_round.duplicate(true)
	var summary: String = combat.roll_summary
	assert(combat.enemy_health == 85)
	assert(ui.world.player.drink_fury_potion())
	assert(combat.last_round == history and combat.roll_summary == summary)
	_round(ui, [3, 3], [3, 3])
	assert(combat.last_round.player_bonus == 4 and combat.last_round.player_total == 16)
	assert(combat.last_round.monster_total == 10 and combat.enemy_health == 79 and combat.health == 99)
	assert(ui.player_dice_tray._result_bonuses == [4])
	assert(ui.player_dice_tray.values_label.get_parsed_text().contains("(3 + 3) × 2 + 4 = 16"))
	assert(combat.roll_summary.contains("[3, 3] × 2 + Bonus 4 = 16"))
	assert(combat.projected_damage_to_player([1, 1], [6, 6]) == 8)
	assert(Game.add_object(ObjectCatalog.Objects.IRON_AXE))
	assert(Game.equip_object(ObjectCatalog.Objects.IRON_AXE))
	assert(combat.player_bonus == 6 and ui.player_hud.bonus_label.text == "6")
	combat.fight_round()
	ui.combat_dice_sequence.cancel()
	assert(combat.fury_active and combat.player_bonus == 6 and POTION not in Game.character.inventory)
	_round(ui, [6, 6], [1, 1])
	assert(combat.last_round.player_total == 30 and combat.enemy_health == 55)
	await _dispose(ui)


func test_all_endings_clear_fury_before_observers_and_next_encounter() -> void:
	for ending: String in ["victory", "escape", "defeat", "rescued"]:
		var ui: DungeonUi = _fixture()
		if ending == "rescued":
			assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		_begin(ui)
		var combat: CombatEncounter = ui.world.player.combat
		var definition: MonsterCatalog.MonsterDefinition = combat.enemy
		assert(ui.world.player.drink_fury_potion())
		var effects: Array[bool] = []
		combat.finished.connect(func(_outcome: String) -> void: effects.append(combat.fury_active))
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
		assert(effects == [false] and not combat.fury_active and POTION not in Game.character.inventory)
		assert(combat.player_bonus == Game.character.base_bonus + Game.character.bonus)
		assert(ui.player_hud.bonus_label.text == str(combat.player_bonus))
		combat.health = 99
		combat.begin(definition)
		assert(not combat.fury_active and combat.player_bonus == Game.character.base_bonus + Game.character.bonus)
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
		assert(not player.drink_fury_potion())
		assert(Game.character.inventory.count(POTION) == 1 and not player.combat.fury_active)
		assert(player.combat.player_bonus == 0)
		get_tree().paused = false
		await _dispose(ui)


func test_strength_health_and_scent_coexist_in_both_activation_orders() -> void:
	for fury_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		for index: int in [ObjectCatalog.Objects.STRENGTH_POTION, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.DRAGON_SCENT_POTION]:
			assert(Game.add_object(index))
		_begin(ui)
		var player: Player = ui.world.player
		player.combat.health = 40
		if fury_first:
			assert(player.drink_fury_potion())
		assert(player.drink_strength_potion())
		assert(player.drink_dragon_scent_potion())
		if not fury_first:
			assert(player.drink_fury_potion())
		assert(player.health_potion.try_use())
		assert(ui.player_dice_tray._count == 2)
		_helper._deliver(ui.player_dice_tray, [2, 3])
		assert(player.combat.health == 45)
		_round(ui, [1, 2, 3], [6, 6])
		assert(player.combat.player_dice_count == 3 and player.combat.player_bonus == 4)
		assert(player.combat.last_round.player_total == 10 and player.combat.last_round.monster_total == 12)
		assert(player.combat.health == 43 and player.combat.enemy.bonus == 4)
		assert(Game.character.inventory.is_empty())
		await _dispose(ui)


func test_protection_rerolls_preserve_four_and_song_uses_recomputed_damage() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]:
		assert(Game.add_object(index))
	_begin(ui)
	assert(ui.world.player.drink_fury_potion())
	_round(ui, [1, 1], [6, 6])
	assert(ui.damage_choice.dialog_text.contains("Perderás 8 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.WITCH_DICE)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.enemy_dice_tray, [6, 6])
	await get_tree().create_timer(0.04).timeout
	ui.damage_choice.choose(ObjectCatalog.Objects.LUCK_PENDAT)
	await get_tree().create_timer(0.04).timeout
	_helper._deliver(ui.player_dice_tray, [6, 1])
	await get_tree().create_timer(0.04).timeout
	assert(ui.damage_choice.dialog_text.contains("Perderás 5 de vida"))
	ui.damage_choice.choose(ObjectCatalog.Objects.DRAGON_SONG)
	await get_tree().create_timer(0.04).timeout
	var result: Dictionary = ui.world.player.combat.last_round
	assert(result.player_dice == [6, 1] and result.monster_dice == [6, 6])
	assert(result.player_bonus == 4 and result.player_total == 11 and result.prevented_damage == 5)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.fury_active)
	assert(ui.player_dice_tray._result_bonuses == [4])
	await _dispose(ui)


func test_fury_prevents_unnecessary_protection_prompt() -> void:
	var ui: DungeonUi = _fixture()
	var protections: Array[int] = [ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]
	for index: int in protections:
		assert(Game.add_object(index))
	_begin(ui)
	assert(ui.world.player.drink_fury_potion())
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
