class_name DiceResultFormatTest
extends Node

const TRAY_SCENE: PackedScene = preload("res://ui/dice/dice_tray.tscn")
const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	return _helper._fixture()


func test_four_formats_preserve_faces_and_colors() -> void:
	var tray: DiceTray = TRAY_SCENE.instantiate() as DiceTray
	add_child(tray)
	tray.last_values.assign([4, 5])
	assert(tray.configure_result(DiceTray.ResultFormat.COMBAT, [2]))
	assert(tray.values_label.get_parsed_text() == "4 + 5 + 2 = 11")
	assert(tray.values_label.text.contains(DiceTray.BONUS_COLOR))
	assert(tray.configure_result(DiceTray.ResultFormat.SUM, [99]))
	assert(tray.values_label.get_parsed_text() == "4 + 5 = 9" and tray._result_bonuses.is_empty())
	assert(tray.configure_result(DiceTray.ResultFormat.OBJECT))
	assert(tray.values_label.get_parsed_text() == "Fila 4 · Col. 5")
	assert(tray.last_values == [4, 5])
	tray.last_values.assign([4])
	assert(tray.configure_result(DiceTray.ResultFormat.RESULT))
	assert(tray.values_label.get_parsed_text() == "4")
	assert(tray.values_label.text.contains(DiceTray.TOTAL_COLOR))
	tray.free()


func test_zero_negative_bonus_extra_dice_and_busy_guards() -> void:
	var tray: DiceTray = TRAY_SCENE.instantiate() as DiceTray
	add_child(tray)
	tray.last_values.assign([6])
	assert(tray.configure_result(DiceTray.ResultFormat.COMBAT))
	assert(tray.values_label.get_parsed_text() == "6 + 0 = 6")
	assert(tray.configure_result(DiceTray.ResultFormat.COMBAT, [-2]))
	assert(tray.values_label.get_parsed_text() == "6 - 2 = 4")
	tray.last_values.assign([1, 2, 3, 4, 5])
	assert(tray.configure_result(DiceTray.ResultFormat.COMBAT, [2]))
	assert(tray.values_label.get_parsed_text().replace("\n", "").ends_with("+ 2 = 17"))
	assert(tray.request_roll(1))
	assert(not tray.configure_result(DiceTray.ResultFormat.OBJECT))
	assert(tray.result_format == DiceTray.ResultFormat.COMBAT)
	tray.cancel_roll()
	assert(tray.configure_result(DiceTray.ResultFormat.RESULT))
	assert(tray._result_bonuses.is_empty() and tray.last_values.is_empty())
	tray.free()


func test_treasure_trap_and_ranged_formats_change_without_leaking_bonuses() -> void:
	var ui: DungeonUi = _fixture()
	var tray: DiceTray = ui.player_dice_tray
	var player: Player = ui.world.player
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	assert(tray.result_format == DiceTray.ResultFormat.OBJECT)
	_helper._deliver(tray, [6, 5])
	assert(tray.values_label.get_parsed_text() == "Fila 6 · Col. 5")
	var next_cell: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	next_cell.room_content = RoomCatalog.RoomContent.PIT
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(tray.result_format == DiceTray.ResultFormat.RESULT)
	_helper._deliver(tray, [6])
	assert(tray.values_label.get_parsed_text() == "6")
	var target: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP * 2)
	target.monster_health = 60
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(tray.result_format == DiceTray.ResultFormat.COMBAT)
	_helper._deliver(tray, [4])
	assert(tray.values_label.get_parsed_text() == "4 + 0 = 4")
	await _helper._dispose(ui)


func test_both_combat_trays_keep_format_during_physical_round() -> void:
	var ui: DungeonUi = _fixture()
	_helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	ui.world.player.combat.fight_round()
	assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.COMBAT)
	assert(ui.enemy_dice_tray.result_format == DiceTray.ResultFormat.COMBAT)
	_helper._deliver(ui.player_dice_tray, [3, 4])
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "3 + 4 + 0 = 7")
	_helper._deliver(ui.enemy_dice_tray, [3, 4])
	assert(ui.enemy_dice_tray.values_label.get_parsed_text() == "3 + 4 + 2 = 9")
	await _helper._dispose(ui)


func test_room_and_monster_selection_use_sum_without_bonus() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	target.initialize(4, 0, false)
	var room: Dictionary = ui.world.level.metadata.rooms[7]
	room["content"] = RoomCatalog.RoomContent.MONSTER
	room["index"] = 4
	room["count"] = 0
	ui.world.construction.begin(Vector2i.UP)
	player._process(10.0)
	assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.SUM)
	_helper._deliver(ui.player_dice_tray, [3, 4])
	assert(ui.world.construction.selection_phase == DungeonConstruction.SelectionPhase.MONSTER)
	assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.SUM)
	_helper._deliver(ui.player_dice_tray, [3, 4])
	assert(ui.player_dice_tray.values_label.get_parsed_text() == "3 + 4 = 7")
	assert(ui.player_dice_tray._result_bonuses.is_empty())
	await _helper._dispose(ui)
