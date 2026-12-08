class_name PitTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	Game.character.health = 150
	Game.character.max_health = 150
	Game.character.base_armor = 300
	var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	cell.room_content = RoomCatalog.RoomContent.PIT
	return ui


func _enter(ui: DungeonUi) -> void:
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(10.0)
	assert(ui.world.player.current_cell.room_content == RoomCatalog.RoomContent.PIT)
	assert(ui.world.player.trap_roll_pending and ui.world.player._trap_rolling)
	assert(ui.player_dice_tray._count == 1)
	assert(ui.world.player.combat.health == 150 and not ui.world.player.is_dead)
	assert(not Game.can_change_equipment())


func test_all_faces_only_one_and_two_force_retreat_without_health_damage() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		var rooms: Dictionary = ui.world.level.metadata.rooms.duplicate(true)
		_enter(ui)
		assert(ui.player_dice_tray.values_label.tooltip_text.contains("Foso"))
		_helper._deliver(ui.player_dice_tray, [face])
		assert(not ui.world.player.is_dead and ui.world.player.combat.health == 150)
		assert(get_tree().paused == (face <= 2))
		assert(not ui.level_actions.confirmation.visible and not ui.level_actions.defeat.visible)
		await get_tree().process_frame
		assert(ui.level_actions.abandonment.tray.busy == (face <= 2))
		assert(not ui.world.player.trap_roll_pending)
		assert(ui.world.level.metadata.rooms == rooms)
		await _dispose(ui)


func test_cancel_invalid_and_late_faces_do_not_resolve_pit() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui)
	ui.world.player.cancel_trap_roll()
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.combat.health == 150 and ui.world.player.trap_roll_pending)
	assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
	_helper._deliver(ui.player_dice_tray, [0])
	assert(ui.world.player.combat.health == 150 and ui.world.player.trap_roll_pending)
	assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
	_helper._deliver(ui.player_dice_tray, [6])
	assert(not ui.world.player.trap_roll_pending and not ui.world.player.is_dead)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.world.player.combat.health == 150)
	await _dispose(ui)


func test_reentering_pit_rolls_again_and_forces_retreat_after_previous_escape() -> void:
	var ui: DungeonUi = _fixture()
	_enter(ui)
	_helper._deliver(ui.player_dice_tray, [3])
	assert(ui.world.player.move_to_adjacent(Vector2i.DOWN))
	ui.world.player._process(10.0)
	_enter(ui)
	_helper._deliver(ui.player_dice_tray, [2])
	assert(not ui.world.player.is_dead and ui.world.player.combat.health == 150 and get_tree().paused)
	await _dispose(ui)


func test_forced_retreat_rolls_separate_die_once_including_equipped_items_and_preserves_life() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
	var inventory: Array = Game.character.inventory.duplicate()
	_enter(ui)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(get_tree().paused and not ui.world.player.is_dead)
	assert(ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory)
	await get_tree().process_frame
	var abandonment: DungeonAbandonment = ui.level_actions.abandonment
	assert(abandonment.forced_by_pit and abandonment.tray.busy and abandonment.tray._count == 1)
	assert(abandonment.tray != ui.player_dice_tray and abandonment.tray._result_bonuses.is_empty())
	assert(not abandonment.completed and Game.character.inventory == inventory)
	assert(not ui.level_actions.confirmation.visible and not ui.level_actions.defeat.visible)
	_helper._deliver(ui.player_dice_tray, [2])
	assert(not abandonment.completed and Game.character.inventory == inventory)
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.completed and abandonment.lost_objects.size() == inventory.size())
	assert(Game.character.inventory.is_empty() and Game.character.equipment.is_empty())
	assert(ui.world.player.combat.health == 150 and abandonment.losses.title.contains("Hoyo"))
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.lost_objects.size() == inventory.size())
	await _dispose(ui)


func test_forced_retreat_partial_losses_restart_healed_with_surviving_inventory() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD))
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	_enter(ui)
	Game.character.health = 17
	_helper._deliver(ui.player_dice_tray, [2])
	await get_tree().process_frame
	var abandonment: DungeonAbandonment = ui.level_actions.abandonment
	_helper._deliver(abandonment.tray, [1])
	assert(abandonment.lost_objects.size() == 1 and Game.character.inventory.size() == 2)
	var survivors: Array = Game.character.inventory.duplicate()
	assert(ui.world.player.combat.health == 17 and not ui.world.player.is_dead)
	Game.character = abandonment.restart_character()
	assert(Game.character.health == 150 and Game.character.inventory == survivors)
	var new_world: World = (load("res://assets/world/world.tscn") as PackedScene).instantiate() as World
	get_tree().root.add_child(new_world)
	assert(new_world.player.grid_position == new_world.level.start_position)
	for index: int in survivors:
		assert(Game.has_object(index))
	new_world.free()
	await _dispose(ui)


func test_forced_loss_roll_failure_cancel_and_empty_inventory_never_kill_or_allow_escape() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.inventory.clear()
	_enter(ui)
	_helper._deliver(ui.player_dice_tray, [1])
	await get_tree().process_frame
	var abandonment: DungeonAbandonment = ui.level_actions.abandonment
	_helper._deliver(abandonment.tray, [0])
	assert(abandonment.phase == DungeonAbandonment.Phase.RETRY and get_tree().paused)
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	abandonment.rolling._input(escape)
	assert(abandonment.rolling.visible and get_tree().paused)
	abandonment._roll()
	abandonment.tray.cancel_roll()
	assert(abandonment.phase == DungeonAbandonment.Phase.RETRY)
	abandonment._roll()
	_helper._deliver(abandonment.tray, [5])
	assert(abandonment.completed and abandonment.lost_objects.is_empty())
	assert(not ui.world.player.is_dead and ui.world.player.combat.health == 150)
	assert(not ui.world.player.move_to_adjacent(Vector2i.DOWN))
	await _dispose(ui)


func test_pendant_declined_pit_result_forces_retreat_without_death() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
	_enter(ui)
	_helper._deliver(ui.player_dice_tray, [1])
	assert(ui.luck_pendant.pending and not get_tree().paused)
	ui.luck_pendant.decline()
	await get_tree().create_timer(0.04).timeout
	assert(get_tree().paused and ui.level_actions.abandonment.forced_by_pit)
	assert(ui.level_actions.abandonment.tray.busy and not ui.world.player.is_dead)
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
