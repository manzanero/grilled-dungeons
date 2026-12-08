class_name VinesEnvironmentTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const ORIGIN = Vector2i(3, 6)
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._visited_cells.clear()
	ui.world.player._visited_cells.append(ui.world.player.current_cell)
	return ui


func _shoot(ui: DungeonUi, distance: int = 3) -> Cell:
	var source: Cell = _helper._monster(ui, ORIGIN + Vector2i.UP * distance)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	return source


func _wait_red(ui: DungeonUi) -> void:
	for attempt: int in range(100):
		if ui.world.ranged_attack.traversal._rolling:
			break
		await get_tree().create_timer(0.01).timeout
	assert(ui.world.ranged_attack.traversal._rolling)
	assert(ui.enemy_dice_tray._count == 1)
	assert(ui.enemy_dice_tray._result_bonuses.is_empty())
	assert(not ui.world.player.combat.active)


func _finish(ui: DungeonUi) -> void:
	for attempt: int in range(100):
		if not ui.world.ranged_attack.traversal.busy:
			break
		await get_tree().create_timer(0.01).timeout
	assert(not ui.world.ranged_attack.traversal.busy)
	ui.world.player._process(10.0)


func test_vine_cast_targets_empty_room_consumes_once_without_damage_roll_or_movement() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP * 3]
	target.room_inventory = [ObjectCatalog.Objects.HEALTH_POTION]
	var rooms: Dictionary = ui.world.level.metadata.rooms.duplicate(true)
	var position: Vector3 = ui.world.player.global_position
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_VINE))
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var generation: int = ui.player_dice_tray._generation
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	assert(target.room_content == RoomCatalog.RoomContent.VINES and target.index == 4)
	assert(target.room_inventory == [ObjectCatalog.Objects.HEALTH_POTION])
	assert(ObjectCatalog.Objects.MAGIC_VINE not in Game.character.inventory)
	assert(Game.character.equipment == equipment)
	assert(ui.player_dice_tray._generation == generation and not ui.player_dice_tray.busy)
	assert(ui.world.player.global_position == position and ui.world.player.combat.health == 99)
	assert(ui.world.level.metadata.rooms == rooms)
	assert(ui.room_hud.room_name_label.text == "Enredaderas mágicas")
	target._update()
	assert(target.special_placeholder.visible)
	assert(target.special_placeholder.texture == preload("res://resources/ui/vines.png"))
	await _dispose(ui)


func test_vine_rejects_monsters_other_contents_unrevealed_diagonal_far_and_walls() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_VINE))
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.MONSTER, RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.PIT, RoomCatalog.RoomContent.TREASSURE, RoomCatalog.RoomContent.HEALING_POOL, RoomCatalog.RoomContent.VINES]:
		target.room_content = content
		assert(ui.world.selection.select_cell(target.grid_position))
		assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
		assert(target.room_content == content)
	target.room_content = RoomCatalog.RoomContent.EMPTY
	target.monster = MonsterCatalog.get_by_index(1)
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	target.monster = null
	target.is_revealed = false
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	target.is_revealed = true
	target.index = 5
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	for coordinate: Vector2i in [ORIGIN + Vector2i(1, -1), ORIGIN + Vector2i.UP * 4]:
		assert(ui.world.selection.select_cell(coordinate))
		assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	assert(ObjectCatalog.Objects.MAGIC_VINE in Game.character.inventory)
	assert(not ui.player_dice_tray.busy and Game.character.equipment.is_empty())
	await _dispose(ui)


func test_player_takes_each_vine_face_directly_on_every_entry_and_can_use_pendant() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		Game.character.armor = 200
		var cell: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
		cell.room_content = RoomCatalog.RoomContent.VINES
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		_helper._deliver(ui.player_dice_tray, [face])
		assert(ui.world.player.combat.health == 99 - face)
		assert(cell.room_content == RoomCatalog.RoomContent.VINES)
		assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
		ui.world.player._process(10.0)
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		_helper._deliver(ui.player_dice_tray, [6])
		assert(ui.luck_pendant.pending)
		ui.luck_pendant.accept()
		await get_tree().create_timer(0.03).timeout
		_helper._deliver(ui.player_dice_tray, [1])
		await get_tree().create_timer(0.03).timeout
		assert(ui.world.player.combat.health == 98 - face)
		await _dispose(ui)


func test_monster_crosses_intermediate_vines_then_gas_and_keeps_damage_for_melee() -> void:
	var ui: DungeonUi = _fixture()
	var vines: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP * 2]
	var landing: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
	vines.room_content = RoomCatalog.RoomContent.VINES
	landing.room_content = RoomCatalog.RoomContent.GAS_HAZARD
	var source: Cell = _shoot(ui)
	ui.world.player._process(10.0)
	await _wait_red(ui)
	assert(ui.world.ranged_attack.traversal.current_cell == vines)
	assert(vines.get_encounter_health() == 11 and source.monster == null)
	assert(landing.monster == null and not ui.world.player.combat.active)
	_helper._deliver(ui.enemy_dice_tray, [4])
	await _finish(ui)
	assert(ui.world.player.combat.active and ui.world.player.combat.round_pending)
	assert(ui.world.player.combat.enemy_health == 6 and landing.monster_health == 6)
	assert(ui.world.player.combat.health == 99)
	assert(vines.room_content == RoomCatalog.RoomContent.VINES and landing.room_content == RoomCatalog.RoomContent.GAS_HAZARD)
	assert(MonsterCatalog.get_by_index(1).max_health == 12)
	assert(ui.world.level.metadata.monsters[7].killed == 0)
	await _dispose(ui)


func test_monster_traps_all_faces_use_same_one_two_rule_as_player() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.BLADE_TRAP, RoomCatalog.RoomContent.FIRE_TRAP]:
		for face: int in range(1, 7):
			var ui: DungeonUi = _fixture()
			var landing: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
			landing.room_content = content
			_shoot(ui, 2)
			await _wait_red(ui)
			_helper._deliver(ui.enemy_dice_tray, [face])
			await _finish(ui)
			assert(ui.world.player.combat.enemy_health == 11 - RoomCatalog.environment_damage(content, face))
			assert(ui.world.player.combat.health == 99)
			assert(landing.room_content == content)
			await _dispose(ui)


func test_monster_gas_and_acid_are_fixed_without_environment_dice() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.level.cells[ORIGIN + Vector2i.UP * 2].room_content = RoomCatalog.RoomContent.GAS_HAZARD
	ui.world.level.cells[ORIGIN + Vector2i.UP].room_content = RoomCatalog.RoomContent.ACID_FOG_HAZARD
	var red_requests: Array[int] = [0]
	ui.enemy_dice_tray.roll_started.connect(func() -> void: red_requests[0] += 1)
	_shoot(ui)
	await _finish(ui)
	assert(red_requests[0] == 0)
	assert(ui.world.player.combat.enemy_health == 8)
	assert(ui.world.player.combat.health == 99)
	await _dispose(ui)


func test_monster_pit_all_faces_kill_only_one_two_and_keep_loot_at_death_cell() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		var pit: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP * 2]
		var landing: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
		pit.room_content = RoomCatalog.RoomContent.PIT
		_shoot(ui)
		ui.world.player._process(10.0)
		await _wait_red(ui)
		_helper._deliver(ui.enemy_dice_tray, [face])
		if face <= 2:
			assert(pit.monster == null and landing.monster == null)
			assert(pit.treasures_remaining == 2 and landing.treasures_remaining == 0)
			assert(not ui.world.player.combat.active and not ui.world.player._approaching_encounter)
			assert(ui.world.level.metadata.monsters[7].killed == 1)
			ui.world.player._process(10.0)
			await get_tree().create_timer(0.05).timeout
			assert(ui.world.player.grid_position == ORIGIN and ui.world.player.combat.health == 99)
			assert(ui.world.player.chest_roll_pending)
			assert(ui.world.selection.selected_cell == pit)
			_helper._deliver(ui.player_dice_tray, [6, 5])
			_helper._deliver(ui.player_dice_tray, [2, 4])
			assert(pit.room_inventory.size() == 2)
		else:
			await _finish(ui)
			assert(ui.world.player.combat.enemy_health == 11)
		assert(pit.room_content == RoomCatalog.RoomContent.PIT)
		await _dispose(ui)


func test_vines_can_kill_monster_before_melee_and_restore_original_hands() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	var original: Dictionary = Game.character.equipment.duplicate()
	var vines: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP * 2]
	vines.room_content = RoomCatalog.RoomContent.VINES
	var source: Cell = _helper._monster(ui, ORIGIN + Vector2i.UP * 3)
	source.monster = MonsterCatalog.MonsterDefinition.new("Pequeño", 5, 2, 0, source.monster.texture_path)
	source.monster.treassure = 2
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	ui.world.player._process(10.0)
	await _wait_red(ui)
	_helper._deliver(ui.enemy_dice_tray, [6])
	assert(vines.get_encounter() == null and vines.treasures_remaining == 2)
	assert(Game.character.equipment == original)
	assert(not ui.world.player.combat.active and not ui.world.player.combat.round_pending)
	assert(ui.world.player.combat.health == 99)
	await _dispose(ui)


func test_failed_or_cancelled_environment_roll_can_resume_without_resetting_health() -> void:
	var ui: DungeonUi = _fixture()
	var landing: Cell = ui.world.level.cells[ORIGIN + Vector2i.UP]
	landing.room_content = RoomCatalog.RoomContent.VINES
	_shoot(ui, 2)
	await _wait_red(ui)
	_helper._deliver(ui.enemy_dice_tray, [0])
	assert(ui.world.ranged_attack.traversal.busy and not ui.world.ranged_attack.traversal._rolling)
	assert(landing.monster_health == 11)
	assert(not ui.world.player.move_to_adjacent(Vector2i.RIGHT))
	await _wait_red(ui)
	ui.world.ranged_attack.cancel()
	_helper._deliver(ui.enemy_dice_tray, [6])
	assert(landing.monster_health == 11 and landing.monster_entry_pending)
	ui.world.player._process(10.0)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	await _wait_red(ui) # Re-entering an unresolved monster cannot skip the danger.
	_helper._deliver(ui.enemy_dice_tray, [4])
	await _finish(ui)
	assert(ui.world.player.combat.enemy_health == 7 and not landing.monster_entry_pending)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
