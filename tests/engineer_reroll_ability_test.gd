class_name EngineerRerollAbilityTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
const WORLD_SCENE: PackedScene = preload("res://assets/world/world.tscn")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.create_character("Ingeniera", 3, 1)
	for entry: Dictionary in ui.world.level.metadata.rooms.values():
		entry["count"] = 1
		entry["used"] = 0
		entry["consumed"] = 0
		entry["index"] = 4
		entry["content"] = RoomCatalog.RoomContent.EMPTY
	for entry: Dictionary in ui.world.level.metadata.monsters.values():
		entry["count"] = 1
		entry["used"] = 0
		entry["killed"] = 0
		entry["index"] = 1
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	return ui


func _preview(ui: DungeonUi, direction: Vector2i = Vector2i.UP) -> void:
	ui.world.level.cells[ui.world.player.grid_position + direction].initialize(4, 0, false)
	ui.world.construction.begin(direction)
	ui.world.player._process(100.0)
	helper._deliver(ui.player_dice_tray, [3, 3])
	if ui.world.construction.selection_phase == DungeonConstruction.SelectionPhase.MONSTER:
		helper._deliver(ui.player_dice_tray, [2, 2])
	assert(ui.world.player.is_building and is_instance_valid(ui.world.construction.preview))


func _used(ui: DungeonUi) -> bool:
	return ui.world.construction.engineer_reroll_used_for(ui.world.construction.target)


func _click(ui: DungeonUi) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	ui.player_hud._on_character_gui_input(press)
	ui.player_hud._on_character_pressed()


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_only_preview_can_activate_without_spending_in_idle_approach_or_first_selection() -> void:
	var ui: DungeonUi = _fixture()
	_click(ui)
	assert(not _used(ui) and (ui.get_node("Log") as Log).error_sound.playing)
	ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.UP].initialize(4, 0, false)
	ui.world.construction.begin(Vector2i.UP)
	_click(ui)
	assert(not _used(ui))
	ui.world.player._process(100.0)
	_click(ui)
	assert(not _used(ui))
	helper._deliver(ui.player_dice_tray, [3, 3])
	assert(ui.world.player.is_building)
	_click(ui)
	assert(_used(ui) and ui.world.player.is_drawing_room)
	await _dispose(ui)


func test_portrait_requests_two_real_dice_discards_first_and_commits_only_second_quota() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var construction: DungeonConstruction = ui.world.construction
	var first: Cell = construction.preview
	var target: Cell = construction.target
	var generation: int = ui.player_dice_tray._generation
	_click(ui)
	assert(_used(ui) and not ui.world.player.is_building)
	assert(not first.visible and construction.preview == null and not target.is_revealed)
	assert(ui.player_dice_tray._count == 2 and ui.player_dice_tray._generation > generation)
	assert(ui.player_dice_tray.result_format == DiceTray.ResultFormat.SUM and ui.player_dice_tray._result_bonuses.is_empty())
	assert(not ui.world.player.can_change_equipment())
	construction.confirm()
	assert(not target.is_revealed)
	helper._deliver(ui.player_dice_tray, [4, 4])
	assert(construction.room_roll == 8 and ui.world.player.is_building)
	assert(not construction.use_engineer_reroll())
	construction.confirm(false)
	assert(target.is_revealed and target.room_roll == 8)
	assert(ui.world.level.metadata.rooms[6].used == 0 and ui.world.level.metadata.rooms[8].used == 1)
	assert(ui.world.player.combat.health == 9)
	await _dispose(ui)


func test_old_monster_is_discarded_new_monster_selected_normally_without_spending_old_quotas() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.level.metadata.rooms[6].content = RoomCatalog.RoomContent.MONSTER
	ui.world.level.metadata.rooms[8].content = RoomCatalog.RoomContent.MONSTER
	_preview(ui)
	assert(ui.world.construction.monster_roll == 4)
	assert(ui.world.construction.use_engineer_reroll())
	assert(ui.world.construction.monster_roll == -1)
	helper._deliver(ui.player_dice_tray, [4, 4])
	assert(ui.world.construction.selection_phase == DungeonConstruction.SelectionPhase.MONSTER)
	assert(not ui.world.construction.use_engineer_reroll())
	helper._deliver(ui.player_dice_tray, [5, 5])
	var target: Cell = ui.world.construction.target
	ui.world.construction.confirm(false)
	assert(target.room_roll == 8 and target.monster_roll == 10 and target.monster != null)
	assert(ui.world.level.metadata.rooms[6].used == 0 and ui.world.level.metadata.monsters[4].used == 0)
	assert(ui.world.level.metadata.rooms[8].used == 1 and ui.world.level.metadata.monsters[10].used == 1)
	await _dispose(ui)


func test_second_empty_room_removes_old_monster_and_exhausted_rooms_follow_normal_fallback() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.level.metadata.rooms[6].content = RoomCatalog.RoomContent.MONSTER
	_preview(ui)
	ui.world.level.metadata.rooms[8].used = 1
	assert(ui.world.construction.use_engineer_reroll())
	helper._deliver(ui.player_dice_tray, [4, 4])
	assert(ui.world.construction.room_roll == 9 and ui.world.construction.monster_roll == -1)
	assert(ui.world.construction.preview.monster == null)
	assert(not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_busy_rotation_other_actions_pause_and_wrong_archetype_reject_without_spending() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var first: Cell = ui.world.construction.preview
	for flag: String in ["is_moving", "trap_roll_pending", "chest_roll_pending", "ring_roll_pending", "ranged_roll_pending", "monster_travel_pending", "is_completed"]:
		ui.world.player.set(flag, true)
		assert(not ui.world.construction.use_engineer_reroll())
		ui.world.player.set(flag, false)
	first.is_rotating = true
	assert(not ui.world.construction.use_engineer_reroll())
	first.is_rotating = false
	ui.enemy_dice_tray.state = DiceTray.State.ROLLING
	assert(not ui.world.construction.use_engineer_reroll())
	ui.enemy_dice_tray.state = DiceTray.State.READY
	get_tree().paused = true
	assert(not ui.world.construction.use_engineer_reroll())
	get_tree().paused = false
	Game.character.archetype = 2
	assert(not ui.world.construction.use_engineer_reroll())
	Game.character.archetype = 3
	assert(not _used(ui) and ui.world.construction.preview == first)
	assert(ui.world.construction.use_engineer_reroll())
	await _dispose(ui)


func test_cancelled_failed_and_malformed_second_rolls_keep_obligation_and_retry_only_pending_selection() -> void:
	for failure: int in range(3):
		var ui: DungeonUi = _fixture()
		_preview(ui)
		assert(ui.world.construction.use_engineer_reroll())
		match failure:
			0: ui.player_dice_tray.cancel_roll()
			1: ui.player_dice_tray._fail("Prueba")
			2: helper._deliver(ui.player_dice_tray, [0, 4])
		assert(ui.world.player.is_drawing_room and not ui.world.player.is_building)
		assert(_used(ui) and ui.world.construction.room_roll == -1)
		helper._deliver(ui.player_dice_tray, [1, 1])
		assert(ui.world.construction.preview == null)
		ui.world.player.move_to_adjacent(Vector2i.UP)
		assert(ui.player_dice_tray.busy)
		helper._deliver(ui.player_dice_tray, [4, 4])
		assert(ui.world.construction.room_roll == 8 and ui.world.player.is_building)
		await _dispose(ui)


func test_failed_monster_roll_keeps_second_room_and_never_repeats_its_room_dice() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	ui.world.level.metadata.rooms[8].content = RoomCatalog.RoomContent.MONSTER
	assert(ui.world.construction.use_engineer_reroll())
	helper._deliver(ui.player_dice_tray, [4, 4])
	ui.player_dice_tray.cancel_roll()
	assert(ui.world.construction.room_roll == 8)
	ui.world.player.move_to_adjacent(Vector2i.UP)
	helper._deliver(ui.player_dice_tray, [5, 5])
	assert(ui.world.construction.room_roll == 8 and ui.world.construction.monster_roll == 10)
	await _dispose(ui)


func test_long_press_inspects_in_preview_without_spending_or_replacing_it() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var first: Cell = ui.world.construction.preview
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible)
	assert(ui.player_hud.ability_details.description.text.contains("Solo se activa en modo preview"))
	assert(ui.player_hud.ability_details.description.text.contains("una vez por sala"))
	assert(not _used(ui) and ui.world.construction.preview == first)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)


func test_each_room_allows_one_reroll_even_with_the_same_room_table_result() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var first_target: Cell = ui.world.construction.target
	assert(ui.world.construction.use_engineer_reroll())
	helper._deliver(ui.player_dice_tray, [4, 4])
	assert(not ui.world.construction.use_engineer_reroll())
	ui.world.construction.confirm(false)
	ui.world.player._process(100.0)
	# The same table result in another coordinate is a different room.
	ui.world.level.metadata.rooms[8].count = 0
	_preview(ui, Vector2i.RIGHT)
	var second_target: Cell = ui.world.construction.target
	assert(not _used(ui) and ui.world.construction.engineer_reroll_used_for(first_target))
	assert(ui.world.construction.use_engineer_reroll())
	helper._deliver(ui.player_dice_tray, [4, 4])
	assert(ui.world.construction.room_roll == 8 and _used(ui))
	assert(not ui.world.construction.use_engineer_reroll())
	ui.world.construction.confirm(false)
	assert(ui.world.construction.engineer_reroll_used_for(first_target))
	assert(ui.world.construction.engineer_reroll_used_for(second_target))
	Game.character = ui.level_actions.abandonment.restart_character()
	var world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(world)
	assert(world.construction._engineer_rerolled_cells.is_empty())
	world.free()
	await _dispose(ui)


func test_cancelling_and_restarting_same_room_does_not_restore_its_reroll() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var target: Cell = ui.world.construction.target
	assert(ui.world.construction.use_engineer_reroll())
	ui.world.construction.cancel_pending_roll()
	ui.world.player._process(100.0)
	_preview(ui)
	assert(ui.world.construction.target == target and _used(ui))
	assert(not ui.world.construction.use_engineer_reroll())
	assert(ui.world.construction.engineer_reroll_rejection_reason().contains("esta sala"))
	await _dispose(ui)
