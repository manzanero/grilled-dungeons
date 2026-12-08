class_name BeerFlaskAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD_SCENE: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Tabernera", 1, 1)
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _click(ui: DungeonUi) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	ui.player_hud._on_character_gui_input(press)
	ui.player_hud._on_character_pressed()


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active)
	return target


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_portrait_click_restores_current_ring_maximum_without_inventory_or_dice() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.has_ring = true
	Game.character.ring_health_bonus = 4
	Game.character.max_health = 12
	ui.world.player.combat.health = 3
	ui.world.health_feedback.clear()
	var inventory: Array = Game.character.inventory.duplicate()
	var blue_generation: int = ui.player_dice_tray._generation
	var red_generation: int = ui.enemy_dice_tray._generation
	_click(ui)
	assert(ui.world.player.combat.health == 12 and bool(Game.character.beer_flask_used))
	assert(Game.character.inventory == inventory and Game.character.max_health == 12)
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(ui.player_dice_tray._generation == blue_generation and ui.enemy_dice_tray._generation == red_generation)
	assert(ui.player_hud.current_health_label.text == "12" and ui.player_hud.max_health_label.text == "12")
	assert(ui.world.health_feedback.active.size() == 1)
	assert(ui.world.health_feedback.healing_label.text == "+9")
	assert(ui.world.health_feedback.sounds[&"healing"].playing)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	assert(not ui.player_hud.character_button.button_pressed)
	await _dispose(ui)


func test_full_health_does_not_spend_use_then_second_heal_is_rejected_with_error_sound() -> void:
	var ui: DungeonUi = _fixture()
	var logger: Log = ui.get_node("Log") as Log
	_click(ui)
	assert(not bool(Game.character.beer_flask_used) and logger.error_sound.playing)
	ui.world.player.combat.health = 2
	logger.error_sound.stop()
	_click(ui)
	assert(ui.world.player.combat.health == 8 and bool(Game.character.beer_flask_used))
	assert(not logger.error_sound.playing)
	ui.world.player.combat.health = 4
	_click(ui)
	assert(ui.world.player.combat.health == 4 and logger.error_sound.playing)
	var last: RichTextLabel = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(last.get_parsed_text().contains("Ya has usado"))
	await _dispose(ui)


func test_healing_at_combat_start_or_between_rounds_preserves_encounter_and_history() -> void:
	for between_rounds: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
		assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
		var target: Cell = _begin(ui)
		if between_rounds:
			ui.world.player.combat.fight_round()
			helper._deliver(ui.player_dice_tray, [1, 1])
			helper._deliver(ui.enemy_dice_tray, [1, 1])
		ui.world.player.combat.health = 1
		var enemy: MonsterCatalog.MonsterDefinition = ui.world.player.combat.enemy
		var enemy_health: int = ui.world.player.combat.enemy_health
		var round_number: int = ui.world.player.combat.round_number
		var history: Dictionary = ui.world.player.combat.last_round.duplicate(true)
		var rolls: String = ui.world.player.combat.roll_summary
		var equipment: Dictionary = Game.character.equipment.duplicate()
		var position: Vector3 = ui.world.player.global_position
		assert(ui.world.player.drink_beer_flask())
		assert(ui.world.player.combat.health == 8 and ui.world.player.combat.active)
		assert(ui.world.player.combat.enemy == enemy and ui.world.player.combat.enemy_health == enemy_health)
		assert(ui.world.player.combat.round_number == round_number and ui.world.player.combat.last_round == history)
		assert(ui.world.player.combat.roll_summary == rolls and not ui.world.player.combat.round_pending)
		assert(Game.character.equipment == equipment and ui.world.player.global_position == position)
		assert(ui.world.player._encounter_cell == target and target.get_encounter() == enemy)
		await _dispose(ui)


func test_player_flags_and_both_busy_trays_reject_without_spending() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 2
	var flags: Array[String] = ["is_moving", "_approaching_encounter", "is_building", "is_drawing_room", "ranged_roll_pending", "ranged_equipment_locked", "monster_travel_pending", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "escape_confirmation_pending"]
	for flag: String in flags:
		ui.world.player.set(flag, true)
		assert(not ui.world.player.drink_beer_flask())
		assert(ui.world.player.combat.health == 2 and not bool(Game.character.beer_flask_used))
		ui.world.player.set(flag, false)
	for flag: String in ["round_pending", "healing_roll_pending", "cloak_roll_pending"]:
		ui.world.player.combat.set(flag, true)
		assert(not ui.world.player.drink_beer_flask())
		ui.world.player.combat.set(flag, false)
	for tray: DiceTray in [ui.player_dice_tray, ui.enemy_dice_tray]:
		for state: DiceTray.State in [DiceTray.State.ROLLING, DiceTray.State.GLOWING, DiceTray.State.HOLDING]:
			tray.state = state
			assert(not ui.world.player.drink_beer_flask())
		tray.state = DiceTray.State.READY
	assert(ui.world.player.combat.health == 2 and not bool(Game.character.beer_flask_used))
	assert(ui.world.player.drink_beer_flask())
	await _dispose(ui)


func test_pause_death_completion_other_archetypes_and_off_center_cannot_heal() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 2
	get_tree().paused = true
	assert(not ui.world.player.drink_beer_flask())
	get_tree().paused = false
	ui.world.player.is_completed = true
	assert(not ui.world.player.drink_beer_flask())
	ui.world.player.is_completed = false
	ui.world.player.global_position += Vector3.RIGHT
	assert(not ui.world.player.drink_beer_flask())
	ui.world.player.global_position = ui.world.player.current_cell.global_position
	Game.character.archetype = 0
	assert(not ui.world.player.drink_beer_flask())
	Game.character.archetype = 1
	ui.world.player.combat.health = 0
	assert(not ui.world.player.drink_beer_flask())
	assert(ui.world.player.combat.health == 0 and not bool(Game.character.beer_flask_used))
	await _dispose(ui)


func test_actual_pending_round_is_untouched_by_rejected_flask() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.world.player.combat.health = 2
	ui.world.player.combat.fight_round()
	var generation: int = ui.player_dice_tray._generation
	assert(not ui.world.player.drink_beer_flask())
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray._generation == generation)
	assert(ui.combat_dice_sequence.phase == CombatDiceSequence.Phase.PLAYER)
	assert(ui.world.player.combat.health == 2 and not bool(Game.character.beer_flask_used))
	await _dispose(ui)


func test_use_persists_across_encounters_and_hud_refreshes_but_new_dungeon_refills() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 2
	assert(ui.world.player.drink_beer_flask())
	_begin(ui)
	ui.world.player.combat.escape()
	ui.world.player._process(10.0)
	ui.player_hud.bind_player(ui.world.player, ui.world.ranged_attack)
	ui.player_hud._refresh()
	assert(bool(Game.character.beer_flask_used) and not ui.world.player.drink_beer_flask())
	Game.character = ui.level_actions.abandonment.restart_character()
	var new_world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(new_world)
	assert(not bool(Game.character.beer_flask_used))
	new_world.player.combat.health = 2
	assert(new_world.player.drink_beer_flask() and new_world.player.combat.health == 8)
	new_world.free()
	await _dispose(ui)


func test_long_press_explains_flask_without_spending_or_healing() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 2
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text.contains("Una vez por mazmorra"))
	assert(ui.player_hud.ability_details.description.text.contains("sin dados"))
	ui.player_hud._on_character_pressed()
	assert(ui.world.player.combat.health == 2 and not bool(Game.character.beer_flask_used))
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_reentrant_health_callback_cannot_consume_or_heal_twice() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.health = 2
	var recursive_results: Array[bool] = []
	var gained: Array[int] = []
	ui.world.player.combat.health_changed.connect(func(delta: int) -> void:
		if delta > 0:
			gained.append(delta)
			recursive_results.append(ui.world.player.drink_beer_flask()))
	assert(ui.world.player.drink_beer_flask())
	assert(recursive_results == [false] and gained == [6])
	assert(ui.world.player.combat.health == 8 and bool(Game.character.beer_flask_used))
	await _dispose(ui)
