class_name RockfallTest
extends Node

const RANGED_TEST = preload("res://tests/ranged_attack_test.gd")
const CELL: PackedScene = preload("res://assets/cell/cell.tscn")
const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = RANGED_TEST.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._visited_cells.clear()
	ui.world.player._visited_cells.append(ui.world.player.current_cell)
	return ui


func _enter_chest(ui: DungeonUi) -> Cell:
	var player: Player = ui.world.player
	var cell: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.room_roll = 10
	player.level.metadata.rooms[10].count = 2
	player.level.metadata.rooms[10].used = 1
	player.level.metadata.rooms[10].consumed = 0
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(player.current_cell == cell)
	return cell


func test_local_collapse_returns_to_previous_room_and_rolls_direct_damage_once() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var previous: Cell = player.current_cell
	var cell: Cell = _enter_chest(ui)
	cell.room_inventory = [ObjectCatalog.Objects.HEALTH_POTION]
	Game.character.base_armor = 100
	var health: int = player.combat.health
	var requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: requests[0] += 1)
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(cell.is_rockfall and cell.room.type == RoomCatalog.RoomType.BLOCK)
	assert(cell.get_openned_ways() == [false, false, false, false])
	assert(cell.room_inventory.is_empty() and cell.treasures_remaining == 0)
	assert(ObjectCatalog.Objects.ROCK_TRAP not in player.inventory)
	assert(not player.chest_roll_pending and player.trap_roll_pending and player.is_moving)
	assert(not Game.can_change_equipment() and player.combat.health == health)
	assert(requests[0] == 1 and player._rockfall_landing == previous)
	player._process(10.0)
	assert(player.current_cell == previous and player.level.current_cell == previous)
	assert(player.global_position.is_equal_approx(previous.global_position))
	_helper._deliver(ui.player_dice_tray, [1, 1]) # Old treasure result is not damage.
	assert(player.combat.health == health)
	await get_tree().create_timer(0.05).timeout
	assert(requests[0] == 2 and ui.player_dice_tray._count == 1)
	_helper._deliver(ui.player_dice_tray, [5])
	assert(player.combat.health == health - 5) # Armor and the 1/2 avoidance rule do not apply.
	assert(not player.trap_roll_pending and not player.is_moving)
	assert(player.level.metadata.rooms[10].consumed == 1)
	assert(not player.move_to_adjacent(Vector2i.UP))
	_helper._deliver(ui.player_dice_tray, [5])
	assert(player.combat.health == health - 5 and requests[0] == 2)
	await _dispose(ui)


func test_retreat_uses_last_actual_room_not_start_or_inspected_room() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var start: Cell = player.current_cell
	assert(player.move_to_adjacent(Vector2i.RIGHT))
	player._process(10.0)
	var previous: Cell = player.current_cell
	var collapsed: Cell = _enter_chest(ui)
	assert(ui.world.selection.select_cell(start.grid_position))
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(player._rockfall_landing == previous and player._rockfall_landing != start)
	player._process(10.0)
	assert(player.current_cell == previous and collapsed.is_rockfall)
	await _dispose(ui)


func test_all_six_damage_faces_inflict_their_value() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		_enter_chest(ui)
		var health: int = player.combat.health
		assert(player.open_chest())
		_helper._deliver(ui.player_dice_tray, [1, 1])
		player._process(10.0)
		await get_tree().create_timer(0.05).timeout
		_helper._deliver(ui.player_dice_tray, [face])
		assert(player.combat.health == health - face)
		await _dispose(ui)


func test_remote_monster_loot_collapses_only_its_room_without_push_or_damage_roll() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var origin: Cell = player.current_cell
	var source: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP * 2)
	var health: int = player.combat.health
	var position: Vector3 = player.global_position
	var requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: requests[0] += 1)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	_helper._deliver(ui.player_dice_tray, [6, 6, 6])
	await get_tree().create_timer(0.05).timeout
	assert(requests[0] == 2 and player.chest_roll_pending)
	_helper._deliver(ui.player_dice_tray, [1, 1])
	await get_tree().create_timer(0.05).timeout
	assert(source.is_rockfall and source.room.type == RoomCatalog.RoomType.BLOCK)
	assert(source.room_inventory.is_empty() and source.treasures_remaining == 0)
	assert(not origin.is_rockfall and player.current_cell == origin)
	assert(player.global_position.is_equal_approx(position) and player.combat.health == health)
	assert(not player.trap_roll_pending and not player.chest_roll_pending and not player.is_moving)
	assert(requests[0] == 2) # Shot + treasure, never a damage die or more treasure.
	assert(ui.world.selection.selected_cell == source)
	assert(ui.room_hud.room_name_label.text == "Sala derrumbada (X)")
	assert(player.level.metadata.monsters[7].killed == 1)
	assert(ObjectCatalog.Objects.ROCK_TRAP not in player.inventory)
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(not player.move_to_adjacent(Vector2i.UP))
	await _dispose(ui)


func test_rockfall_is_not_rejected_as_duplicate_or_collected_as_an_item() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var cell: Cell = _enter_chest(ui)
	# Legacy/seeded inventory entries must not turn this trap into a reroll.
	Game.add_object(ObjectCatalog.Objects.ROCK_TRAP)
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(cell.is_rockfall and player.trap_roll_pending)
	assert(player.inventory.count(ObjectCatalog.Objects.ROCK_TRAP) == 1)
	assert(cell.room_inventory.is_empty())
	await _dispose(ui)


func test_damage_failure_can_retry_and_cancel_invalidates_queued_damage() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_enter_chest(ui)
	var health: int = player.combat.health
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	player._process(10.0)
	await get_tree().create_timer(0.05).timeout
	_helper._deliver(ui.player_dice_tray, [0])
	assert(player.trap_roll_pending and not player._trap_rolling and player.combat.health == health)
	assert(not player.move_to_adjacent(Vector2i.RIGHT))
	assert(player._trap_rolling and ui.player_dice_tray._count == 1)
	_helper._deliver(ui.player_dice_tray, [4])
	assert(player.combat.health == health - 4)
	await _dispose(ui)
	ui = _fixture()
	player = ui.world.player
	_enter_chest(ui)
	health = player.combat.health
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	player._process(10.0)
	player.cancel_trap_roll(true)
	await get_tree().create_timer(0.05).timeout
	assert(not player.trap_roll_pending and not ui.player_dice_tray.busy)
	_helper._deliver(ui.player_dice_tray, [6])
	assert(player.combat.health == health)
	await _dispose(ui)


func test_lethal_rockfall_damage_is_resolved_after_the_retreat() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var previous: Cell = player.current_cell
	_enter_chest(ui)
	player.combat.health = 1
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	player._process(10.0)
	await get_tree().create_timer(0.05).timeout
	_helper._deliver(ui.player_dice_tray, [6])
	assert(player.is_dead and player.current_cell == previous)
	assert(player.global_position.is_equal_approx(previous.global_position))
	assert(not player.is_moving and not player.trap_roll_pending)
	await _dispose(ui)


func test_optional_rockfall_mesh_keeps_x_rules_and_resets_on_initialize() -> void:
	var cell: Cell = CELL.instantiate() as Cell
	add_child(cell)
	cell.initialize(4, 0, true)
	cell.collapse_by_rocks()
	cell._update()
	assert(cell.mesh_instance.mesh == load(RoomCatalog.get_by_index(5).mesh_path))
	var custom_mesh: Mesh = load(RoomCatalog.get_by_index(2).mesh_path) as Mesh
	cell.rockfall_mesh = custom_mesh
	cell._update()
	assert(cell.mesh_instance.mesh == custom_mesh)
	assert(cell.room.type == RoomCatalog.RoomType.BLOCK)
	assert(cell.get_openned_ways() == [false, false, false, false])
	cell.initialize(4, 0, true)
	cell._update()
	assert(not cell.is_rockfall and cell.mesh_instance.mesh != custom_mesh)
	cell.free()


func test_missing_previous_room_is_safe_and_does_not_invent_a_destination() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var cell: Cell = player.current_cell
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	var health: int = player.combat.health
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(cell.is_rockfall and not player.is_moving)
	await get_tree().create_timer(0.05).timeout
	_helper._deliver(ui.player_dice_tray, [2])
	assert(player.combat.health == health - 2 and player.current_cell == cell)
	await _dispose(ui)


func test_rockfall_entry_is_not_granted_as_default_starting_equipment() -> void:
	_helper = RANGED_TEST.new() as RangedAttackTest
	add_child(_helper)
	Game.create_character("Inicio sin trampa en mochila", 5, 1)
	Game.dungeon_id = 1
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	assert(ObjectCatalog.Objects.ROCK_TRAP not in Game.character.inventory)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
