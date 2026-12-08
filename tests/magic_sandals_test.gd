class_name MagicSandalsTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const ORIGIN = Vector2i(3, 6)
var _helper: RangedAttackTest


func _fixture(equipped: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	if equipped:
		assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	return ui


func _assert_rescued(ui: DungeonUi, position: Vector2i = ORIGIN) -> void:
	assert(ui.world.player.combat.health == 1 and not ui.world.player.is_dead)
	assert(ui.world.player.grid_position == position)
	assert(ui.world.player.current_cell == ui.world.level.cells[position])
	assert(ui.world.level.current_cell == ui.world.player.current_cell)
	assert(ui.world.player.global_position == ui.world.player.current_cell.global_position)
	assert(not ui.world.player.is_moving and not ui.world.player.combat.active)
	assert(not ui.world.player.trap_roll_pending and not ui.world.player.chest_roll_pending)
	assert(ObjectCatalog.Objects.MAGIC_SANDALS not in Game.character.inventory)
	assert(not Game.character.equipment.has("shoes"))
	assert(ui.world.player.combat.outcome == "rescued")
	await get_tree().create_timer(0.04).timeout
	assert(not ui.level_actions.defeat.visible and not get_tree().paused)


func test_inventory_only_or_other_shoes_do_not_prevent_death() -> void:
	for boots: bool in [false, true]:
		var ui: DungeonUi = _fixture(false)
		if boots:
			assert(Game.equip_object(ObjectCatalog.Objects.TALKING_BOOTS))
		ui.world.player.combat.apply_environment_damage(100, "Mortal")
		assert(ui.world.player.is_dead)
		assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
		await _dispose(ui)


func test_environmental_causes_rescue_once_preserving_ring_inventory_and_dungeon() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.FIRE_TRAP, RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD, RoomCatalog.RoomContent.VINES]:
		var ui: DungeonUi = _fixture()
		Game.character.health = 1
		Game.character.has_ring = true
		assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
		var equipment: Dictionary = Game.character.equipment.duplicate()
		equipment.erase("shoes")
		var inventory: Array = Game.character.inventory.duplicate()
		inventory.erase(ObjectCatalog.Objects.MAGIC_SANDALS)
		var rooms: Dictionary = ui.world.level.metadata.rooms.duplicate(true)
		var target: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
		target.room_content = content
		target.room_inventory = [ObjectCatalog.Objects.HEALTH_POTION]
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		if RoomCatalog.requires_environment_roll(content):
			_helper._deliver(ui.player_dice_tray, [1])
		await _assert_rescued(ui)
		assert(Game.character.has_ring and Game.character.equipment == equipment)
		assert(Game.character.inventory == inventory and ui.world.level.metadata.rooms == rooms)
		assert(target.room_content == content and target.room_inventory == [ObjectCatalog.Objects.HEALTH_POTION])
		ui.world.player.combat.apply_environment_damage(1, "Segunda muerte")
		assert(ui.world.player.is_dead)
		await _dispose(ui)


func test_combat_mortal_blow_preserves_damaged_monster_and_does_not_emit_defeat() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ORIGIN + Vector2i.UP)
	target.monster_health = 5
	Game.character.health = 1
	var outcomes: Array[String] = []
	ui.world.player.combat.finished.connect(func(outcome: String) -> void: outcomes.append(outcome))
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	ui.world.player.combat.resolve_round([1, 1], [6, 6])
	await _assert_rescued(ui)
	assert(outcomes == ["rescued"])
	assert(target.get_encounter_health() == 5 and target.treasures_remaining == 0)
	assert(ui.world.level.metadata.monsters[7].killed == 0)
	assert(Game.can_change_equipment())
	await _dispose(ui)


func test_lethal_escape_is_also_rescued() -> void:
	var ui: DungeonUi = _fixture()
	_helper._monster(ui, ORIGIN + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	Game.character.health = 1
	ui.world.player.combat.escape()
	await _assert_rescued(ui)
	await _dispose(ui)


func test_collapsed_start_uses_last_valid_visited_room_without_retriggering_terrain() -> void:
	var ui: DungeonUi = _fixture()
	var safe: Cell = ui.world.level.cells[ORIGIN + Vector2i.RIGHT]
	safe.room_content = RoomCatalog.RoomContent.VINES
	ui.world.player._visited_cells.append(safe)
	ui.world.player._start_cell.collapse_by_rocks()
	ui.world.player.combat.apply_environment_damage(200, "Derrumbe mortal")
	await _assert_rescued(ui, safe.grid_position)
	assert(not ui.player_dice_tray.busy and safe.room_content == RoomCatalog.RoomContent.VINES)
	await _dispose(ui)


func test_rockfall_damage_does_not_resume_old_landing_effects_after_rescue() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.health = 1
	var collapsed: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
	collapsed.collapse_by_rocks()
	ui.world.player._rockfall_damage = true
	ui.world.player._rockfall_landing = ui.world.player.current_cell
	ui.world.player._trap_cell = collapsed
	ui.world.player.trap_roll_pending = true
	ui.world.player._trap_rolling = true
	ui.world.player.current_cell.room_content = RoomCatalog.RoomContent.VINES
	_helper._deliver(ui.player_dice_tray, [6])
	await _assert_rescued(ui)
	assert(not ui.world.player._rockfall_damage and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_pendant_resolves_before_sandals_and_saving_reroll_does_not_consume_them() -> void:
	for reroll: int in [1, 6]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
		ui.world.level.cells[ORIGIN + Vector2i.UP].room_content = RoomCatalog.RoomContent.PIT
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		_helper._deliver(ui.player_dice_tray, [1])
		assert(ui.luck_pendant.pending and ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
		ui.luck_pendant.accept()
		await get_tree().create_timer(0.03).timeout
		_helper._deliver(ui.player_dice_tray, [reroll])
		await get_tree().create_timer(0.03).timeout
		if reroll <= 2:
			assert(get_tree().paused and ui.level_actions.abandonment.forced_by_pit)
			assert(not ui.world.player.is_dead and ui.world.player.combat.health == 99)
			assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
			assert(Game.character.equipment.shoes == ObjectCatalog.Objects.MAGIC_SANDALS)
		else:
			assert(ui.world.player.combat.health == 99)
			assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
			assert(ui.world.player.grid_position == ORIGIN + Vector2i.UP)
		await _dispose(ui)


func test_nonlethal_damage_does_not_consume_and_no_valid_room_does_not_crash() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.apply_environment_damage(1, "Daño leve")
	assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
	ui.world.player._visited_cells.clear()
	ui.world.player._start_cell.collapse_by_rocks()
	ui.world.player.combat.apply_environment_damage(200, "Sin destino")
	assert(ui.world.player.is_dead and ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
