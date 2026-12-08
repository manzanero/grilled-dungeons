class_name CircularSelectionTest
extends Node

const DEFINITION = preload("res://data/dungeon_definition.gd")
const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")


func _table() -> Dictionary:
	var result: Dictionary = {}
	for value: int in range(2, 13):
		result[value] = {"count": 1, "used": 0}
	return result


func test_available_roll_is_kept_and_consecutive_exhausted_entries_are_skipped() -> void:
	var table: Dictionary = _table()
	assert(DEFINITION.resolve_roll(table, 7) == 7)
	table[7].used = 1
	table[8].used = 1
	table[9].used = 1
	var before: Dictionary = table.duplicate(true)
	assert(DEFINITION.resolve_roll(table, 7) == 10)
	assert(table == before) # Resolving never consumes uses.


func test_twelve_wraps_to_two_and_keeps_scanning_if_two_is_exhausted() -> void:
	var table: Dictionary = _table()
	table[12].used = 1
	assert(DEFINITION.resolve_roll(table, 12) == 2)
	table[2].used = 1
	table[3].used = 1
	assert(DEFINITION.resolve_roll(table, 12) == 4)


func test_zero_count_is_unlimited_even_with_nonzero_used() -> void:
	var table: Dictionary = _table()
	table[12].used = 1
	table[2] = {"count": 0, "used": 999}
	assert(DEFINITION.resolve_roll(table, 12) == 2)
	assert(DEFINITION.resolve_roll(table, 2) == 2)


func test_empty_sparse_and_fully_exhausted_tables_finish_without_looping() -> void:
	var table: Dictionary = _table()
	for value: int in table:
		table[value].used = 1
	assert(DEFINITION.resolve_roll(table, 7) == 0)
	assert(DEFINITION.resolve_roll({}, 12) == 0)
	assert(DEFINITION.resolve_roll({5: {"count": 1, "used": 0}}, 12) == 5)
	assert(DEFINITION.resolve_roll(table, 1) == 0 and DEFINITION.resolve_roll(table, 13) == 0)
	assert(DEFINITION.get_roll(table) == 0)


func test_probabilities_transfer_exhausted_rolls_to_next_available_entry() -> void:
	var table: Dictionary = _table()
	table[2].used = 1
	table[3].used = 1
	table[12].used = 1
	# 4 receives its own 3 combinations plus 2's 1, 3's 2 and 12's 1.
	assert(is_equal_approx(DEFINITION.probability(table, 4), 100.0 * 7.0 / 36.0))
	assert(DEFINITION.probability(table, 2) == 0.0 and DEFINITION.probability(table, 12) == 0.0)
	var total: float = 0.0
	for value: int in range(2, 13):
		total += DEFINITION.probability(table, value)
	assert(is_equal_approx(total, 100.0))


func _fixture() -> DungeonUi:
	Game.create_character("Selección circular", 5, 1)
	Game.dungeon_id = 1
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	var player: Player = ui.world.player
	player.set_process(false)
	player.current_cell.initialize(4, 0, true)
	var target: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	target.initialize(4, 0, false)
	for table: Dictionary in [player.level.metadata.rooms, player.level.metadata.monsters]:
		for value: int in table:
			table[value]["count"] = 1
			table[value]["used"] = 1
	return ui


func _deliver(tray: DiceTray, values: Array[int]) -> void:
	tray._stop_pending()
	tray.roller.rolling = false
	tray.state = DiceTray.State.READY
	tray.last_values = values.duplicate()
	tray.result_ready.emit(values)


func test_room_wraps_and_skips_without_requesting_another_physical_roll() -> void:
	var ui: DungeonUi = _fixture()
	var construction: DungeonConstruction = ui.world.construction
	var rooms: Dictionary = ui.world.level.metadata.rooms
	rooms[4]["used"] = 0
	rooms[4]["index"] = 4
	rooms[4]["content"] = RoomCatalog.RoomContent.EMPTY
	var requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: requests[0] += 1)
	construction.begin(Vector2i.UP)
	ui.world.player._process(1000.0)
	assert(requests[0] == 1)
	_deliver(ui.player_dice_tray, [6, 6])
	assert(construction.room_roll == 4 and construction.preview != null)
	assert(requests[0] == 1 and ui.player_dice_tray.last_values == [6, 6])
	assert(rooms[4].used == 0 and rooms[12].used == 1)
	var log_line: RichTextLabel = ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel
	assert(log_line.get_parsed_text().contains("Sala 12 agotada"))
	assert(log_line.get_parsed_text().contains("disponible, 4"))
	construction.confirm(false)
	assert(rooms[4].used == 1 and rooms[12].used == 1)
	await _dispose(ui)


func test_monster_wraps_to_two_with_only_the_expected_room_and_monster_rolls() -> void:
	var ui: DungeonUi = _fixture()
	var construction: DungeonConstruction = ui.world.construction
	var rooms: Dictionary = ui.world.level.metadata.rooms
	var monsters: Dictionary = ui.world.level.metadata.monsters
	rooms[12]["used"] = 0
	rooms[12]["index"] = 4
	rooms[12]["content"] = RoomCatalog.RoomContent.MONSTER
	monsters[2]["used"] = 0
	monsters[2]["index"] = 1
	var requests: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: requests[0] += 1)
	construction.begin(Vector2i.UP)
	ui.world.player._process(1000.0)
	_deliver(ui.player_dice_tray, [6, 6])
	assert(construction.selection_phase == DungeonConstruction.SelectionPhase.MONSTER and requests[0] == 2)
	_deliver(ui.player_dice_tray, [6, 6])
	assert(construction.room_roll == 12 and construction.monster_roll == 2)
	assert(construction.preview.monster.name == "Golem" and requests[0] == 2)
	assert(monsters[2].used == 0)
	construction.confirm(false)
	assert(rooms[12].used == 1 and monsters[2].used == 1 and monsters[12].used == 1)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	ui.free()
	await get_tree().create_timer(0.7).timeout
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	for child: Node in music.get_children():
		(child as AudioStreamPlayer).stop()
