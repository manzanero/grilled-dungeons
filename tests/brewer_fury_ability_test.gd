class_name BrewerFuryAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD_SCENE: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Cervecero", 2, 1)
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active)
	return target


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_portrait_kills_once_without_dice_and_preserves_inventory_health_and_round() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _begin(ui)
	var enemy_health: int = ui.world.player.combat.enemy_health
	var inventory: Array = Game.character.inventory.duplicate()
	var blue_generation: int = ui.player_dice_tray._generation
	var red_generation: int = ui.enemy_dice_tray._generation
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.pressed = true
	press.button_index = MOUSE_BUTTON_LEFT
	ui.player_hud._on_character_gui_input(press)
	ui.player_hud._on_character_pressed()
	assert(bool(Game.character.brewer_fury_used))
	assert(not ui.world.player.combat.active and ui.world.player.combat.outcome == "victory")
	assert(ui.world.player.combat.enemy_health == 0 and target.get_encounter() == null)
	assert(ui.world.player.combat.health == 9 and Game.character.inventory == inventory)
	assert(ui.world.player.combat.round_number == 0 and ui.world.player.combat.last_round.is_empty())
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	assert(ui.player_dice_tray._generation == blue_generation and ui.enemy_dice_tray._generation == red_generation)
	assert(ui.world.health_feedback.active.back().amount == enemy_health)
	assert(ui.world.health_feedback.active.back().kind == &"inflict")
	assert(ui.world.health_feedback.sounds[&"inflict"].playing)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	assert(not ui.player_hud.character_button.button_pressed)
	await _dispose(ui)


func test_normal_victory_grants_treasure_counter_and_all_equipped_healing_once() -> void:
	var ui: DungeonUi = _fixture()
	for item: int in [ObjectCatalog.Objects.VAMPIRE_FANGS, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.MAGIC_SWORD]:
		assert(Game.add_object(item))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
	var target: Cell = _begin(ui)
	ui.world.player.combat.health = 2
	assert(ui.world.player.use_brewer_fury())
	assert(ui.world.player.combat.health == 5 and target.treasures_remaining == 2)
	assert(int(ui.world.level.metadata.monsters[7].killed) == 1)
	assert(not ui.world.player.chest_roll_pending)
	assert(not ui.world.player.resolve_monster_defeat(target))
	ui.world.player._on_combat_finished("victory")
	assert(ui.world.player.combat.health == 5 and int(ui.world.level.metadata.monsters[7].killed) == 1)
	assert(target.treasures_remaining == 2)
	await _dispose(ui)


func test_between_rounds_keeps_history_and_kills_only_remaining_health() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	ui.world.player.combat.fight_round()
	helper._deliver(ui.player_dice_tray, [3, 3])
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	var history: Dictionary = ui.world.player.combat.last_round.duplicate(true)
	var rolls: String = ui.world.player.combat.roll_summary
	var health: int = ui.world.player.combat.enemy_health
	ui.world.health_feedback.clear()
	assert(ui.world.player.use_brewer_fury())
	assert(ui.world.player.combat.round_number == 1)
	assert(ui.world.player.combat.last_round == history and ui.world.player.combat.roll_summary == rolls)
	assert(ui.world.health_feedback.active[0].amount == health)
	await _dispose(ui)


func test_exit_and_relocated_dragons_are_immune_without_spending_or_rewards() -> void:
	for relocated: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		Game.character.has_ring = true
		var target: Cell = ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.UP]
		var exit_cell: Cell = ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.RIGHT]
		if relocated:
			exit_cell.is_exit = true
			exit_cell.dragon_cleared = false
			target.monster = MonsterCatalog.get_by_index(0)
			target.dragon_origin = exit_cell
		else:
			target.is_exit = true
			target.dragon_cleared = false
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		var health: int = ui.world.player.combat.enemy_health
		assert(ui.world.player.is_fighting_dragon())
		assert(not ui.world.player.use_brewer_fury())
		assert(not ui.world.player.combat.resolve_brewer_fury())
		assert(not bool(Game.character.brewer_fury_used))
		assert(ui.world.player.combat.active and ui.world.player.combat.enemy_health == health)
		assert(not target.dragon_cleared and target.treasures_remaining == 0)
		assert((ui.get_node("Log") as Log).error_sound.playing)
		await _dispose(ui)


func test_pending_flags_and_busy_trays_do_not_spend_or_damage() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _begin(ui)
	var health: int = ui.world.player.combat.enemy_health
	for flag: String in ["is_moving", "_approaching_encounter", "is_building", "is_drawing_room", "ranged_roll_pending", "ranged_equipment_locked", "monster_travel_pending", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "escape_confirmation_pending", "is_completed"]:
		ui.world.player.set(flag, true)
		assert(not ui.world.player.use_brewer_fury())
		ui.world.player.set(flag, false)
	for flag: String in ["round_pending", "healing_roll_pending", "cloak_roll_pending", "opening_shot_pending"]:
		ui.world.player.combat.set(flag, true)
		assert(not ui.world.player.use_brewer_fury())
		assert(not ui.world.player.combat.resolve_brewer_fury())
		ui.world.player.combat.set(flag, false)
	for tray: DiceTray in [ui.player_dice_tray, ui.enemy_dice_tray]:
		tray.state = DiceTray.State.ROLLING
		assert(not ui.world.player.use_brewer_fury())
		tray.state = DiceTray.State.READY
	get_tree().paused = true
	assert(not ui.world.player.use_brewer_fury())
	get_tree().paused = false
	assert(not bool(Game.character.brewer_fury_used) and ui.world.player.combat.enemy_health == health)
	assert(target.get_encounter() == ui.world.player.combat.enemy)
	assert(ui.world.player.use_brewer_fury())
	await _dispose(ui)


func test_empty_combat_stale_target_other_archetype_and_death_do_not_spend() -> void:
	var ui: DungeonUi = _fixture()
	assert(not ui.world.player.use_brewer_fury())
	var target: Cell = _begin(ui)
	var definition: MonsterCatalog.MonsterDefinition = target.monster
	target.monster = null
	assert(not ui.world.player.use_brewer_fury())
	target.monster = definition
	Game.character.archetype = 1
	assert(not ui.world.player.use_brewer_fury())
	assert(not ui.world.player.combat.resolve_brewer_fury())
	Game.character.archetype = 2
	ui.world.player.combat.health = 0
	assert(not ui.world.player.use_brewer_fury())
	assert(not bool(Game.character.brewer_fury_used) and target.get_encounter() == definition)
	await _dispose(ui)


func test_once_per_dungeon_survives_next_encounter_refresh_and_resets_in_new_attempt() -> void:
	var ui: DungeonUi = _fixture()
	var first: Cell = _begin(ui)
	# Isolate the ability limit from the normal pending treasure rolls on arrival.
	first.monster.treassure = 0
	assert(ui.world.player.use_brewer_fury())
	ui.world.player._process(10.0)
	_begin(ui)
	ui.player_hud.bind_player(ui.world.player, ui.world.ranged_attack)
	ui.player_hud._refresh()
	var health: int = ui.world.player.combat.enemy_health
	assert(not ui.world.player.use_brewer_fury())
	assert(ui.world.player.combat.active and ui.world.player.combat.enemy_health == health)
	assert(bool(Game.character.brewer_fury_used) and (ui.get_node("Log") as Log).error_sound.playing)
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(world)
	assert(not bool(Game.character.brewer_fury_used))
	world.free()
	await _dispose(ui)


func test_long_press_explains_without_activation_or_rejection() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var before: int = ui.world.player.combat.enemy_health
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text.contains("Una vez por mazmorra"))
	assert(ui.player_hud.ability_details.description.text.contains("No funciona contra el dragón"))
	assert(not bool(Game.character.brewer_fury_used) and ui.world.player.combat.enemy_health == before)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_fury_potion_is_independent_and_its_bonus_expires_on_ability_victory() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.FURY_POTION))
	_begin(ui)
	assert(ui.world.player.drink_fury_potion())
	assert(ui.world.player.combat.fury_active and not bool(Game.character.brewer_fury_used))
	assert(ui.world.player.use_brewer_fury())
	assert(not ui.world.player.combat.fury_active and bool(Game.character.brewer_fury_used))
	assert(ui.world.player.combat.player_bonus == int(Game.character.base_bonus))
	await _dispose(ui)


func test_damage_observer_cannot_reenter_and_duplicate_victory_rewards() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var reentered: Array[bool] = []
	ui.world.player.combat.enemy_damaged.connect(func(_amount: int) -> void:
		reentered.append(ui.world.player.use_brewer_fury()))
	assert(ui.world.player.use_brewer_fury())
	assert(reentered == [false] and int(ui.world.level.metadata.monsters[7].killed) == 1)
	await _dispose(ui)
