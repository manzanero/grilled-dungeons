class_name BombTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const BOMB = ObjectCatalog.Objects.BOMB
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	assert(Game.add_object(BOMB))
	return ui


func _trap(ui: DungeonUi, content: RoomCatalog.RoomContent = RoomCatalog.RoomContent.SPEAR_TRAP, direction: Vector2i = Vector2i.UP, distance: int = 2) -> Cell:
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + direction * distance]
	target.initialize(1, 1 if direction.x != 0 else 0, true, target.theme)
	target.monster = null
	target.room_content = content
	assert(ui.world.selection.select_cell(target.grid_position))
	return target


func test_all_four_traps_become_revealed_crosses_without_dice_movement_or_damage() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.BLADE_TRAP, RoomCatalog.RoomContent.FIRE_TRAP]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui, content)
		var position: Vector3 = ui.world.player.global_position
		var current: Cell = ui.world.player.current_cell
		var equipment: Dictionary = Game.character.equipment.duplicate()
		var metadata: Dictionary = ui.world.level.metadata.duplicate(true)
		var rolls: Array[int] = [0, 0]
		ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
		ui.enemy_dice_tray.roll_started.connect(func() -> void: rolls[1] += 1)
		assert(ui.world.ranged_attack.try_use(BOMB))
		target._update()
		assert(target.index == 4 and target.is_revealed and target.quarter_rotation == 0)
		assert(target.room_content == RoomCatalog.RoomContent.EMPTY and target.get_encounter() == null)
		assert(target.mesh_instance.mesh != null and not target.is_rockfall)
		for opened: bool in target.get_openned_ways():
			assert(opened)
		assert(rolls == [0, 0] and not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
		assert(ui.world.player.global_position == position and ui.world.player.current_cell == current)
		assert(not ui.world.player.is_moving and ui.world.player.combat.health == 99)
		assert(BOMB not in Game.character.inventory and Game.character.equipment == equipment)
		assert(ui.world.level.metadata == metadata)
		assert(ui.world.selection.selected_cell == target and ui.world.selection._marker.visible)
		assert(ui.room_hud.room_name_label.text == "Sala Despejada")
		assert(not ui.world.ranged_attack.try_use(BOMB))
		await _dispose(ui)


func test_traps_can_be_destroyed_at_one_to_four_cells_and_in_all_cardinal_directions() -> void:
	for distance: int in range(1, 5):
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui, RoomCatalog.RoomContent.SPRING_TRAP, Vector2i.UP, distance)
		var logs: int = ui.logs_container.get_child_count()
		assert(ui.world.ranged_attack.can_use(BOMB, target))
		assert(ui.logs_container.get_child_count() == logs)
		assert(ui.world.ranged_attack.try_use(BOMB) and target.index == 4)
		await _dispose(ui)
	for direction: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui, RoomCatalog.RoomContent.BLADE_TRAP, direction, 1)
		assert(ui.world.ranged_attack.try_use(BOMB) and target.index == 4)
		await _dispose(ui)


func test_unknown_diagonal_far_closed_paths_and_blocked_cells_do_not_spend() -> void:
	for mode: int in range(9):
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui)
		var middle: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
		match mode:
			0: target.is_revealed = false
			1:
				target = ui.world.level.cells[ui.world.player.grid_position + Vector2i(1, -1)]
				target.room_content = RoomCatalog.RoomContent.SPEAR_TRAP
				assert(ui.world.selection.select_cell(target.grid_position))
			2: target = _trap(ui, RoomCatalog.RoomContent.SPEAR_TRAP, Vector2i.UP, 5)
			3:
				ui.world.player.current_cell.index = 1
				ui.world.player.current_cell.quarter_rotation = 1
			4:
				middle.index = 1
				middle.quarter_rotation = 1
			5: middle.is_revealed = false
			6: _helper._monster(ui, middle.grid_position)
			7: target.index = RoomCatalog.RoomType.BLOCK
			8: target.is_rockfall = true
		var index_before: int = target.index
		var content_before: RoomCatalog.RoomContent = target.room_content
		assert(not ui.world.ranged_attack.try_use(BOMB))
		assert(BOMB in Game.character.inventory and target.index == index_before)
		assert(target.room_content == content_before and not ui.player_dice_tray.busy)
		await _dispose(ui)


func test_other_hazards_and_nontrap_contents_are_not_destroyed() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.EMPTY, RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD, RoomCatalog.RoomContent.PIT, RoomCatalog.RoomContent.VINES, RoomCatalog.RoomContent.TREASSURE, RoomCatalog.RoomContent.HEALING_POOL]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui, content)
		assert(not ui.world.ranged_attack.try_use(BOMB))
		assert(BOMB in Game.character.inventory and target.index == 1)
		assert(target.room_content == content and not ui.player_dice_tray.busy)
		await _dispose(ui)


func test_monster_on_trap_uses_two_damage_dice_and_does_not_also_destroy_the_trap() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _trap(ui)
	_helper._monster(ui, target.grid_position)
	target.room_content = RoomCatalog.RoomContent.SPEAR_TRAP
	target.monster_health = 1
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	assert(ui.world.ranged_attack.try_use(BOMB))
	assert(ui.player_dice_tray.busy and ui.player_dice_tray._count == 2)
	assert(BOMB in Game.character.inventory and target.index == 1)
	assert(target.room_content == RoomCatalog.RoomContent.SPEAR_TRAP)
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(BOMB not in Game.character.inventory and target.get_encounter() == null)
	assert(target.index == 1 and target.room_content == RoomCatalog.RoomContent.SPEAR_TRAP)
	assert(target.treasures_remaining == 2 and Game.character.equipment == equipment)
	assert(ui.world.player.combat.health == 99)
	await _dispose(ui)


func test_cancelled_invalid_and_late_monster_results_never_consume_or_convert() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui)
		_helper._monster(ui, target.grid_position)
		target.room_content = RoomCatalog.RoomContent.FIRE_TRAP
		assert(ui.world.ranged_attack.try_use(BOMB))
		if mode == 0:
			ui.world.ranged_attack.cancel()
		elif mode == 1:
			_helper._deliver(ui.player_dice_tray, [0, 3])
		else:
			_helper._deliver(ui.player_dice_tray, [6])
		var late: Array[int] = [6, 6]
		ui.player_dice_tray.result_ready.emit(late)
		assert(BOMB in Game.character.inventory and target.get_encounter() != null)
		assert(target.index == 1 and target.room_content == RoomCatalog.RoomContent.FIRE_TRAP)
		assert(target.get_encounter_health() == 12 and not ui.player_dice_tray.busy)
		await _dispose(ui)


func test_missing_selection_or_item_and_pending_actions_never_destroy_trap() -> void:
	for mode: int in range(18):
		var ui: DungeonUi = _fixture()
		var target: Cell = _trap(ui)
		var player: Player = ui.world.player
		match mode:
			0: ui.world.selection.clear()
			1: assert(Game.remove_object(BOMB))
			2: player.is_moving = true
			3: player._approaching_encounter = true
			4: player.combat.begin(MonsterCatalog.get_by_index(1))
			5: player.trap_roll_pending = true
			6: player.chest_roll_pending = true
			7: player.is_building = true
			8: player.is_drawing_room = true
			9: player.ranged_roll_pending = true
			10: player.combat.health = 0
			11: player.is_completed = true
			12: get_tree().paused = true
			13: assert(ui.player_dice_tray.request_roll(2))
			14: assert(ui.enemy_dice_tray.request_roll(2))
			15: player.global_position += Vector3(0.2, 0, 0)
			16: player.combat.healing_roll_pending = true
			17: player.combat.round_pending = true
		assert(not ui.world.ranged_attack.try_use(BOMB))
		assert((BOMB in Game.character.inventory) == (mode != 1))
		assert(target.index == 1 and target.room_content == RoomCatalog.RoomContent.SPEAR_TRAP)
		get_tree().paused = false
		await _dispose(ui)


func test_conversion_preserves_loot_theme_special_flags_and_quota_bookkeeping() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _trap(ui)
	target.has_ring = true
	target.is_exit = true
	target.dragon_cleared = true
	target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
	target.treasures_remaining = 1
	target.room_roll = 8
	ui.world.level.metadata.rooms[8].used = 1
	ui.world.level.metadata.rooms[8].consumed = 1
	var metadata: Dictionary = ui.world.level.metadata.duplicate(true)
	var theme: int = target.theme
	assert(ui.world.ranged_attack.try_use(BOMB))
	assert(target.index == 4 and target.room_content == RoomCatalog.RoomContent.EMPTY)
	assert(target.theme == theme and target.has_ring and target.is_exit and target.dragon_cleared)
	assert(target.room_inventory == [ObjectCatalog.Objects.IRON_AXE] and target.treasures_remaining == 1)
	assert(target.room_roll == 8 and ui.world.level.metadata == metadata)
	assert(not Game.character.has_ring and not ui.world.player.pick_up_room_object(ObjectCatalog.Objects.IRON_AXE))
	assert(ui.room_hud._room_cards[0].activation_button.disabled)
	await _dispose(ui)


func test_entering_destroyed_trap_is_safe_without_environment_roll() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _trap(ui, RoomCatalog.RoomContent.FIRE_TRAP, Vector2i.UP, 1)
	ui.world.player.combat.health = 40
	assert(Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS))
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	assert(ui.world.ranged_attack.try_use(BOMB))
	assert(ui.world.player.combat.health == 40)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.current_cell == target and ui.world.player.combat.health == 40)
	assert(not ui.world.player.trap_roll_pending and not ui.player_dice_tray.busy)
	assert(not ui.world.player.combat.active and not ui.enemy_dice_tray.busy)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
