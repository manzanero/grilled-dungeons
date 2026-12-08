class_name TeleportCrystalTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const CRYSTAL = ObjectCatalog.Objects.TELEPORT_CRYSTAL
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._start_cell = ui.world.player.current_cell
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	assert(Game.add_object(CRYSTAL))
	return ui


func _target(ui: DungeonUi, offset: Vector2i = Vector2i(2, -3), revealed: bool = false) -> Cell:
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + offset]
	cell.initialize(1 if revealed else 0, 1, revealed, cell.theme)
	assert(ui.world.selection.select_cell(cell.grid_position))
	return cell


func test_unknown_diagonal_at_five_becomes_cross_and_arrives_instantly_without_room_rolls() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = _target(ui)
	var metadata: Dictionary = player.level.metadata.duplicate(true)
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var rolls: Array[int] = [0, 0, 0]
	ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
	ui.enemy_dice_tray.roll_started.connect(func() -> void: rolls[1] += 1)
	player.construction_requested.connect(func(_direction: Vector2i) -> void: rolls[2] += 1)
	player.current_cell.index = RoomCatalog.RoomType.BLOCK
	var middle: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	middle.initialize(5, 0, false)
	middle.room_content = RoomCatalog.RoomContent.PIT
	assert(ui.world.selection.use_teleport_crystal())
	target._update()
	assert(target.is_revealed and target.index == 4 and target.quarter_rotation == 0)
	assert(target.mesh_instance.mesh != null)
	for opened: bool in target.get_openned_ways():
		assert(opened)
	assert(player.current_cell == target and player.level.current_cell == target)
	assert(player.global_position == target.global_position and player.grid_position == target.grid_position)
	assert(player._destination == target.grid_position and player._destination_position == target.global_position)
	assert(player._visited_cells.back() == target and player.combat.health == 99 and not player.is_moving)
	assert(CRYSTAL not in Game.character.inventory and Game.character.equipment == equipment)
	assert(rolls == [0, 0, 0] and player.level.metadata == metadata)
	assert(target.room_roll == -1 and target.monster_roll == -1)
	assert(not ui.world.selection._marker.visible and ui.world.selection.selected_cell == null)
	assert(not ui.player_dice_tray.busy and not ui.enemy_dice_tray.busy)
	player._process(10.0)
	assert(player.current_cell == target and not ui.world.selection.use_teleport_crystal())
	var next_cell: Cell = player.level.cells[target.grid_position + Vector2i.UP]
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(player.current_cell == next_cell and player.global_position == next_cell.global_position)
	await _dispose(ui)


func test_revealed_destinations_at_one_to_five_preserve_layout_content_and_loot() -> void:
	for distance: int in range(1, 6):
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, Vector2i.UP * distance, true)
		target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
		target.room_roll = 8
		target.monster_roll = 7
		target.is_cavern = true
		var theme: int = target.theme
		var logs: int = ui.logs_container.get_child_count()
		assert(ui.world.player.teleport_rejection_reason(target).is_empty())
		assert(ui.logs_container.get_child_count() == logs)
		assert(ui.world.selection.use_teleport_crystal())
		assert(target.index == 1 and target.quarter_rotation == 1 and target.theme == theme)
		assert(target.room_content == RoomCatalog.RoomContent.EMPTY and target.is_cavern)
		assert(target.room_inventory == [ObjectCatalog.Objects.IRON_AXE])
		assert(target.room_roll == 8 and target.monster_roll == 7)
		assert(ui.world.player.can_interact_room_inventory())
		assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.IRON_AXE))
		assert(ObjectCatalog.Objects.IRON_AXE in Game.character.inventory)
		await _dispose(ui)


func test_missing_selection_item_current_cell_far_and_foreign_targets_do_not_spend() -> void:
	for mode: int in range(7):
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui)
		var position: Vector3 = ui.world.player.global_position
		var fake: Cell
		match mode:
			0: ui.world.selection.clear()
			1: assert(Game.remove_object(CRYSTAL))
			2: target = ui.world.player.current_cell
			3: target = _target(ui, Vector2i.UP * 6)
			4: target = _target(ui, Vector2i(3, -3))
			5, 6:
				fake = Cell.new()
				fake.grid_position = Vector2i(99, 99) if mode == 5 else target.grid_position
				target = fake
		var result: bool = ui.world.selection.use_teleport_crystal() if mode < 2 else ui.world.player.use_teleport_crystal(target)
		assert(not result and ui.world.player.global_position == position)
		assert((CRYSTAL in Game.character.inventory) == (mode != 1))
		if fake != null:
			fake.free()
		assert(not ui.player_dice_tray.busy and not ui.world.player.is_moving)
		await _dispose(ui)


func test_blocked_collapsed_occupied_and_locked_exit_targets_are_preserved() -> void:
	for mode: int in range(8):
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui, Vector2i.UP * 2, mode % 2 == 0)
		match mode:
			0, 1: target.index = RoomCatalog.RoomType.BLOCK
			2, 3: target.is_rockfall = true
			4, 5: target.monster = MonsterCatalog.get_by_index(1)
			6:
				target.is_exit = true
				target.dragon_cleared = true
			7:
				target.is_exit = true
				Game.character.has_ring = true
		var index: int = target.index
		var revealed: bool = target.is_revealed
		var position: Vector3 = ui.world.player.global_position
		assert(not ui.world.selection.use_teleport_crystal())
		assert(CRYSTAL in Game.character.inventory and target.index == index and target.is_revealed == revealed)
		assert(ui.world.player.global_position == position and not ui.player_dice_tray.busy)
		await _dispose(ui)


func test_pending_actions_combat_pause_death_and_off_center_never_move_or_reveal() -> void:
	for mode: int in range(17):
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui)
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
			14: player.combat.round_pending = true
			15: player.combat.begin(MonsterCatalog.get_by_index(1))
			16: player.global_position += Vector3(0.2, 0, 0)
		var position: Vector3 = player.global_position
		assert(not player.use_teleport_crystal(target))
		assert(CRYSTAL in Game.character.inventory and target.index == 0 and not target.is_revealed)
		assert(player.global_position == position)
		get_tree().paused = false
		await _dispose(ui)


func test_traps_pit_and_vines_at_destination_apply_one_normal_environment_die() -> void:
	for revealed: bool in [false, true]:
		for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.BLADE_TRAP, RoomCatalog.RoomContent.FIRE_TRAP, RoomCatalog.RoomContent.PIT, RoomCatalog.RoomContent.VINES]:
			var ui: DungeonUi = _fixture()
			var target: Cell = _target(ui, Vector2i(2, -2), revealed)
			target.room_content = content
			ui.world.player.combat.health = 40
			assert(ui.world.selection.use_teleport_crystal())
			assert(CRYSTAL not in Game.character.inventory and ui.world.player.current_cell == target)
			assert(target.room_content == content and target.index == (1 if revealed else 4))
			assert(ui.world.player.trap_roll_pending and ui.player_dice_tray._count == 1)
			assert(ui.player_dice_tray._result_bonuses.is_empty() and not ui.enemy_dice_tray.busy)
			_helper._deliver(ui.player_dice_tray, [3])
			assert(not ui.world.player.trap_roll_pending)
			assert(ui.world.player.combat.health == (37 if content == RoomCatalog.RoomContent.VINES else 40))
			await _dispose(ui)


func test_fixed_hazards_damage_normally_and_lethal_rescue_never_refunds_crystal_or_opens_old_loot() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD]:
		var ui: DungeonUi = _fixture()
		var target: Cell = _target(ui)
		target.room_content = content
		ui.world.player.combat.health = 40
		assert(ui.world.selection.use_teleport_crystal())
		assert(ui.world.player.combat.health == 40 - RoomCatalog.get_content_damage(content))
		assert(CRYSTAL not in Game.character.inventory and not ui.player_dice_tray.busy)
		await _dispose(ui)
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui)
	var start: Cell = ui.world.player.current_cell
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	target.room_content = RoomCatalog.RoomContent.ACID_FOG_HAZARD
	target.treasures_remaining = 1
	ui.world.player.combat.health = 1
	assert(ui.world.selection.use_teleport_crystal())
	assert(ui.world.player.current_cell == start and ui.world.player.combat.health == 1)
	assert(CRYSTAL not in Game.character.inventory and ObjectCatalog.Objects.MAGIC_SANDALS not in Game.character.inventory)
	assert(target.index == 4 and target.is_revealed and target.treasures_remaining == 1)
	assert(not ui.world.player.chest_roll_pending and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_inventory_activation_collects_ring_and_starts_destination_loot_only_once() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui)
	target.has_ring = true
	target.treasures_remaining = 1
	target.room_inventory.append(ObjectCatalog.Objects.IRON_AXE)
	var card: ObjectCard = ui.player_hud._inventory_cards[Game.character.inventory.find(CRYSTAL)]
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(CRYSTAL not in Game.character.inventory and not target.has_ring and Game.character.has_ring)
	assert(target.index == 4 and target.room_inventory == [ObjectCatalog.Objects.IRON_AXE])
	assert(ui.world.player.ring_roll_pending and not ui.world.player.chest_roll_pending)
	assert(ui.player_dice_tray._count == 1)
	_helper._deliver(ui.player_dice_tray, [3])
	ui.world.player.magic_ring._process(0.0)
	assert(Game.character.ring_health_bonus == 3)
	assert(ui.world.player.chest_roll_pending and ui.world.player._chest_cell == target)
	assert(ui.player_dice_tray._count == 2 and not ui.enemy_dice_tray.busy)
	assert(not ui.world.player.use_teleport_crystal(target))
	assert(ui.world.player.current_cell == target and ui.world.player.chest_roll_pending)
	await _dispose(ui)


func test_cleared_exit_still_requires_ring_then_allows_normal_completion() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _target(ui)
	target.is_exit = true
	target.dragon_cleared = true
	assert(not ui.world.selection.use_teleport_crystal())
	assert(CRYSTAL in Game.character.inventory and not target.is_revealed)
	Game.character.has_ring = true
	ui.world.player.dungeon_completed.disconnect(ui._on_dungeon_completed)
	var completions: Array[int] = [0]
	ui.world.player.dungeon_completed.connect(func() -> void: completions[0] += 1)
	assert(ui.world.selection.use_teleport_crystal())
	assert(target.is_exit and target.dragon_cleared and target.index == 4)
	assert(ui.world.player.current_cell == target and completions == [1])
	assert(CRYSTAL not in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
