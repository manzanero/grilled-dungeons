class_name FairyAbilityTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture(archetype: int = 9) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.create_character("Exploradora", archetype, 1)
	Game.character.health = 30
	Game.character.max_health = 30
	Game.events.stats_changed.emit()
	return ui


func _enter(ui: DungeonUi, content: RoomCatalog.RoomContent) -> Cell:
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_content = content
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	return cell


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null


func _begin_encounter(ui: DungeonUi, dragon: bool = false) -> Cell:
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	if dragon:
		target.monster = MonsterCatalog.get_by_index(0)
		target.is_exit = true
		Game.character.has_ring = true
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and not ui.world.player.is_moving)
	return target


func test_escape_is_immediate_without_dialog_damage_or_bear_sacrifice_at_one_health() -> void:
	for bear: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		if bear:
			assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
		Game.character.health = 1
		var target: Cell = _begin_encounter(ui)
		assert(not ui.escape_confirmation.visible and ui.world.player.combat.active)
		ui.world.player.combat.enemy_health = 1
		var inventory: Array = Game.character.inventory.duplicate()
		assert(ui.world.player.request_escape())
		assert(ui.world.player.combat.outcome == "escape" and not ui.world.player.combat.active)
		assert(ui.world.player.combat.health == 1 and not ui.world.player.is_dead)
		assert(Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR) == bear)
		assert(Game.character.inventory == inventory and not ui.player_dice_tray.busy)
		assert(target.get_encounter_health() == target.get_encounter().max_health)
		assert(not ui.escape_confirmation.visible and not get_tree().paused)
		assert(not ui.world.player.escape_confirmation_pending)
		assert(not ui.world.player.request_escape())
		await _dispose(ui)


func test_exit_dragon_can_be_escaped_without_victory_or_loot_or_clearing_exit() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	var target: Cell = _begin_encounter(ui, true)
	assert(ui.world.player.is_fighting_dragon())
	var monsters: Dictionary = ui.world.level.metadata.monsters.duplicate(true)
	ui.world.player.combat.enemy_health = 1
	assert(ui.world.player.request_escape())
	assert(ui.world.player.combat.health == 30 and Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(not target.dragon_cleared and target.get_encounter() != null)
	assert(target.get_encounter_health() == target.get_encounter().max_health)
	assert(target.treasures_remaining == 0 and ui.world.level.metadata.monsters == monsters)
	assert(Game.character.has_ring and not ui.world.player.is_completed)
	await _dispose(ui)


func test_retreat_direction_returns_to_origin_and_can_be_repeated_after_reentry() -> void:
	var ui: DungeonUi = _fixture()
	var origin: Cell = ui.world.player.current_cell
	_begin_encounter(ui)
	assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
	assert(ui.world.player.combat.outcome == "escape" and ui.world.player.is_moving)
	ui.world.player._process(10.0)
	assert(ui.world.player.current_cell == origin and ui.world.player.global_position == origin.global_position)
	assert(not ui.world.player.is_moving and Game.can_change_equipment())
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.combat.active and ui.world.player.request_escape())
	assert(ui.world.player.combat.health == 30 and not get_tree().paused)
	await _dispose(ui)


func test_pending_rounds_dice_movement_pause_and_death_still_block_fairy_escape() -> void:
	for mode: int in range(8):
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
		_begin_encounter(ui)
		match mode:
			0: ui.world.player.combat.round_pending = true
			1: ui.world.player.combat.healing_roll_pending = true
			2: ui.world.player.combat.cloak_roll_pending = true
			3: ui.world.player.is_moving = true
			4: ui.world.player.monster_travel_pending = true
			5: get_tree().paused = true
			6: assert(ui.player_dice_tray.request_roll(2))
			7: ui.world.player.combat.health = 0
		assert(not ui.world.player.request_escape())
		assert(ui.world.player.combat.active and Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR))
		assert(not ui.escape_confirmation.visible)
		get_tree().paused = false
		await _dispose(ui)


func test_backend_escape_also_preserves_fairy_health_and_bear() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR))
	_begin_encounter(ui)
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.outcome == "escape" and ui.world.player.combat.health == 30)
	assert(Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR))
	await _dispose(ui)


func test_reentrant_stat_observer_cannot_escape_twice_during_effect_cleanup() -> void:
	var ui: DungeonUi = _fixture()
	_begin_encounter(ui)
	ui.world.player.combat.fury_active = true
	var outcomes: Array[String] = []
	ui.world.player.combat.finished.connect(func(result: String) -> void: outcomes.append(result))
	var observer: Callable = func() -> void:
		assert(not ui.world.player.request_escape())
	Game.events.stats_changed.connect(observer)
	assert(ui.world.player.request_escape())
	Game.events.stats_changed.disconnect(observer)
	assert(outcomes == ["escape"] and ui.world.player.combat.health == 30)
	assert(not ui.world.player.combat.fury_active)
	await _dispose(ui)


func test_four_traps_and_pit_are_ignored_without_dice_damage_or_consumption() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.BLADE_TRAP, RoomCatalog.RoomContent.FIRE_TRAP, RoomCatalog.RoomContent.PIT]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
		var inventory: Array = Game.character.inventory.duplicate()
		var rooms: Dictionary = ui.world.level.metadata.rooms.duplicate(true)
		var cell: Cell = _enter(ui, content)
		assert(not ui.world.player.trap_roll_pending and not ui.player_dice_tray.busy)
		assert(not ui.luck_pendant.pending and not ui.damage_choice.pending)
		assert(ui.world.player.combat.health == 30 and not ui.world.player.is_dead)
		assert(cell.room_content == content and ui.world.level.metadata.rooms == rooms)
		assert(Game.character.inventory == inventory and Game.can_change_equipment())
		assert(not get_tree().paused and not ui.level_actions.abandonment.forced_by_pit)
		assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
		ui.world.player._process(10.0)
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		assert(not ui.player_dice_tray.busy and ui.world.player.combat.health == 30)
		await _dispose(ui)


func test_gas_acid_and_vines_still_hurt_normally() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD, RoomCatalog.RoomContent.VINES]:
		var ui: DungeonUi = _fixture()
		_enter(ui, content)
		if content == RoomCatalog.RoomContent.VINES:
			assert(ui.world.player.trap_roll_pending)
			_helper._deliver(ui.player_dice_tray, [4])
		assert(ui.world.player.combat.health == 30 - RoomCatalog.environment_damage(content, 4))
		await _dispose(ui)


func test_rockfall_still_collapses_and_rolls_damage() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui, RoomCatalog.RoomContent.TREASSURE)
	assert(ui.world.player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	ui.world.player._process(10.0)
	await get_tree().process_frame
	assert(ui.world.player._rockfall_damage and ui.world.player.trap_roll_pending)
	_helper._deliver(ui.player_dice_tray, [3])
	assert(ui.world.player.combat.health == 27)
	await _dispose(ui)


func test_teleport_into_pit_preserves_immunity_without_extra_roll() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.TELEPORT_CRYSTAL))
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP * 2]
	cell.room_content = RoomCatalog.RoomContent.PIT
	assert(ui.world.selection.select_cell(cell.grid_position))
	assert(ui.world.selection.use_teleport_crystal())
	assert(ui.world.player.current_cell == cell and ui.world.player.combat.health == 30)
	assert(not ui.player_dice_tray.busy and not get_tree().paused)
	await _dispose(ui)


func test_other_archetypes_still_roll_for_traps() -> void:
	for archetype: int in [0, 5, 7]:
		var ui: DungeonUi = _fixture(archetype)
		_enter(ui, RoomCatalog.RoomContent.SPRING_TRAP)
		assert(ui.world.player.trap_roll_pending and ui.player_dice_tray.busy)
		_helper._deliver(ui.player_dice_tray, [1])
		assert(ui.world.player.combat.health == 29)
		await _dispose(ui)


func test_portrait_explains_passive_and_long_press_is_read_only() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud._on_character_pressed()
	assert((ui.get_node("Log") as Log).error_sound.playing)
	(ui.get_node("Log") as Log).error_sound.stop()
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text.contains("hoyos"))
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	assert(ui.world.player.combat.health == 30 and not ui.player_dice_tray.busy)
	await _dispose(ui)
