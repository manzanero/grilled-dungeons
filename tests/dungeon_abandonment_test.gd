class_name DungeonAbandonmentTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const WORLD_SCENE: PackedScene = preload("res://assets/world/world.tscn")
var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	return _helper._fixture()


func _accept(ui: DungeonUi) -> DungeonAbandonment:
	(ui.get_node("%LeaveButton") as Button).pressed.emit()
	assert(ui.level_actions.confirmation.visible and get_tree().paused)
	ui.level_actions._on_confirmed()
	return ui.level_actions.abandonment


func test_r_does_nothing_and_leave_cancel_preserves_inventory_health_and_board() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	var cell: Cell = ui.world.player.current_cell
	var health: int = int(Game.character.health)
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = true
	ui.world.player._unhandled_input(event)
	assert(not ui.level_actions.confirmation.visible and not get_tree().paused)
	(ui.get_node("%LeaveButton") as Button).pressed.emit()
	assert(ui.level_actions.confirmation.dialog_text.contains("1d6"))
	assert(ui.level_actions.confirmation.get_cancel_button().has_focus())
	ui.level_actions._cancel()
	assert(not get_tree().paused and not ui.level_actions.confirmation.visible)
	assert(Game.character.inventory == inventory and int(Game.character.health) == health)
	assert(ui.world.player.current_cell == cell)
	assert(ui.level_actions.abandonment.phase == DungeonAbandonment.Phase.IDLE)
	await _helper._dispose(ui)


func test_physical_roll_has_no_bonuses_and_losses_are_unique_include_equipped_items() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
	assert(Game.add_object(ObjectCatalog.Objects.IRON_AXE))
	var inventory: Array = Game.character.inventory.duplicate()
	var abandonment: DungeonAbandonment = _accept(ui)
	assert(abandonment.tray != ui.player_dice_tray)
	assert(abandonment.tray.busy and abandonment.tray._count == 1)
	assert(abandonment.tray._result_bonuses.is_empty() and get_tree().paused)
	assert(Game.character.inventory == inventory)
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.completed and abandonment.die_result == 6)
	assert(abandonment.lost_objects.size() == inventory.size())
	assert(Game.character.inventory.is_empty() and Game.character.equipment.is_empty())
	assert(abandonment.lost_cards.get_child_count() == inventory.size())
	for index: int in range(abandonment.lost_cards.get_child_count()):
		var card: ObjectCard = abandonment.lost_cards.get_child(index) as ObjectCard
		assert(card.object_index == abandonment.lost_objects[index])
		assert(card.object_texture_rect.texture == ObjectCatalog.get_texture(card.object_index))
		assert(card.inspection_only and card.activation_locked and not card.activated)
		card._on_activation_button_pressed()
		card._on_hold_started()
		assert(not card.activated and not card._holding)
	assert(Game.character.inventory.is_empty())
	assert(abandonment.losses.get_ok_button().text == "Continuar")
	assert(get_tree().paused and is_instance_valid(ui.world.player.current_cell))
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.lost_objects.size() == inventory.size())
	await _helper._dispose(ui)


func test_partial_loss_keeps_other_objects_and_restart_grants_starting_item_if_missing() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD))
	assert(Game.add_object(ObjectCatalog.Objects.IRON_AXE))
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	Game.character.has_ring = true
	Game.character.ring_health_bonus = 4
	Game.character.max_health = 103
	Game.character.health = 1
	var abandonment: DungeonAbandonment = _accept(ui)
	_helper._deliver(abandonment.tray, [2])
	assert(abandonment.lost_objects.size() == 2 and Game.character.inventory.size() == 2)
	var survivors: Array = Game.character.inventory.duplicate()
	var restarted: Dictionary = abandonment.restart_character()
	assert(restarted.inventory == survivors and restarted.health == 99 and restarted.max_health == 99)
	assert(not restarted.has_ring and not restarted.has_bear and restarted.ring_health_bonus == 0)
	assert(restarted.name == "Arquero" and restarted.difficulty == 1 and Game.dungeon_id == 1)
	Game.character = restarted
	var new_world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(new_world)
	var expected: Array = survivors.duplicate()
	var starting_item: int = int(new_world.level.metadata.get("starting_item", -1))
	if starting_item >= 0 and starting_item != ObjectCatalog.Objects.ROCK_TRAP and starting_item not in expected:
		expected.append(starting_item)
	assert(Game.character.inventory == expected)
	assert(new_world.player.current_cell == new_world.level.cells[new_world.level.start_position])
	new_world.free()
	await _helper._dispose(ui)


func test_empty_inventory_still_rolls_and_only_continue_emits_once() -> void:
	var ui: DungeonUi = _fixture()
	Game.character.inventory.clear()
	var abandonment: DungeonAbandonment = _accept(ui)
	var emitted: Array[int] = [0]
	abandonment.continued.disconnect(ui.level_actions._on_restart_continued)
	abandonment.continued.connect(func() -> void: emitted[0] += 1)
	_helper._deliver(abandonment.tray, [5])
	assert(abandonment.lost_objects.is_empty() and abandonment.completed)
	assert(abandonment.no_losses_label.visible)
	assert(abandonment.lost_cards.get_child_count() == 0)
	assert(not (abandonment.lost_cards.get_parent() as Control).visible)
	abandonment.show_losses()
	assert(emitted[0] == 0 and get_tree().paused)
	abandonment._continue()
	abandonment._continue()
	assert(emitted[0] == 1)
	await _helper._dispose(ui)


func test_six_losses_show_six_cards_without_duplicates_when_dialog_reopens() -> void:
	var ui: DungeonUi = _fixture()
	for object_id: int in [ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.MAGIC_SANDALS]:
		assert(Game.add_object(object_id))
	var abandonment: DungeonAbandonment = _accept(ui)
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.lost_cards.get_child_count() == 6)
	assert(abandonment.lost_cards.columns == 3 and not abandonment.no_losses_label.visible)
	abandonment.show_losses()
	_helper._deliver(abandonment.tray, [6])
	assert(abandonment.lost_cards.get_child_count() == 6)
	await _helper._dispose(ui)


func test_restart_restores_lost_starting_item_but_never_duplicates_retained_one() -> void:
	var ui: DungeonUi = _fixture()
	var starting_item: int = int(ui.world.level.metadata.starting_item)
	assert(starting_item > ObjectCatalog.Objects.ROCK_TRAP)
	# Lose every object, including the starting one, then enter a fresh dungeon.
	assert(Game.add_object(starting_item))
	var abandonment: DungeonAbandonment = _accept(ui)
	_helper._deliver(abandonment.tray, [6])
	assert(starting_item in abandonment.lost_objects and Game.character.inventory.is_empty())
	Game.character = abandonment.restart_character()
	var new_world: World = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(new_world)
	assert(Game.character.inventory == [starting_item])
	new_world.free()
	# Enter again with that item retained: there must still be exactly one.
	Game.character = abandonment.restart_character()
	new_world = WORLD_SCENE.instantiate() as World
	get_tree().root.add_child(new_world)
	assert(Game.character.inventory == [starting_item])
	new_world.free()
	await _helper._dispose(ui)


func test_failed_invalid_and_cancelled_rolls_require_retry_without_losing_items() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	var abandonment: DungeonAbandonment = _accept(ui)
	_helper._deliver(abandonment.tray, [0])
	assert(abandonment.phase == DungeonAbandonment.Phase.RETRY and not abandonment.completed)
	assert(Game.character.inventory == inventory and get_tree().paused)
	abandonment._roll()
	abandonment.tray.cancel_roll()
	assert(abandonment.phase == DungeonAbandonment.Phase.RETRY)
	abandonment._roll()
	abandonment.tray._fail("Prueba de fallo")
	assert(not abandonment.rolling.get_ok_button().disabled)
	assert(Game.character.inventory == inventory)
	abandonment._roll()
	_helper._deliver(abandonment.tray, [1])
	assert(abandonment.completed and abandonment.lost_objects.size() == 1)
	await _helper._dispose(ui)


func test_accept_cancels_pending_ranged_roll_and_ignores_its_late_result() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(ui.world.player.ranged_roll_pending)
	var abandonment: DungeonAbandonment = _accept(ui)
	assert(not ui.world.player.ranged_roll_pending and not ui.player_dice_tray.busy)
	var monster_health: int = target.get_encounter_health()
	_helper._deliver(ui.player_dice_tray, [6])
	assert(target.get_encounter_health() == monster_health and not abandonment.completed)
	_helper._deliver(abandonment.tray, [1])
	assert(abandonment.completed)
	await _helper._dispose(ui)


func test_defeat_only_offers_menu_and_leave_never_starts_restart_or_penalty() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	ui.world.player.combat.health = 0
	ui.level_actions._show_defeat()
	assert(ui.level_actions.defeat.visible and get_tree().paused)
	var buttons: Array[Button] = []
	for child: Node in ui.level_actions.defeat.get_ok_button().get_parent().get_children():
		if child is Button and (child as Button).visible:
			buttons.append(child as Button)
	assert(buttons.size() == 1 and buttons[0].text == "Volver al menú")
	ui.level_actions.request_leave()
	ui.level_actions._show_confirmation(LevelActions.Action.RESTART)
	ui.level_actions._pending = LevelActions.Action.RESTART
	ui.level_actions._on_confirmed()
	assert(not ui.level_actions.confirmation.visible and ui.level_actions.defeat.visible)
	assert(ui.level_actions.abandonment.phase == DungeonAbandonment.Phase.IDLE)
	assert(not ui.level_actions.abandonment.tray.busy)
	assert(Game.character.inventory == inventory and ui.world.player.combat.health == 0)
	await _helper._dispose(ui)


func test_death_before_accepting_leave_confirmation_prevents_penalty() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	ui.level_actions.request_leave()
	assert(ui.level_actions.confirmation.visible)
	ui.world.player.combat.health = 0
	ui.level_actions._on_confirmed()
	assert(ui.level_actions.defeat.visible and not ui.level_actions.confirmation.visible)
	assert(ui.level_actions.abandonment.phase == DungeonAbandonment.Phase.IDLE)
	assert(Game.character.inventory == inventory and ui.world.player.combat.health == 0)
	await _helper._dispose(ui)


func test_death_rejects_queued_restart_and_completed_losses_cannot_revive_character() -> void:
	var ui: DungeonUi = _fixture()
	var inventory: Array = Game.character.inventory.duplicate()
	ui.world.player.combat.health = 0
	ui.level_actions.abandonment.completed = true
	ui.level_actions._transitioning = true
	ui.level_actions._on_restart_continued()
	ui.level_actions._perform_action(LevelActions.Action.RESTART)
	ui.level_actions._cancel()
	assert(ui.level_actions.defeat.visible and get_tree().paused)
	assert(not ui.level_actions.abandonment.losses.visible)
	assert(not ui.level_actions._transitioning and ui.level_actions._pending == LevelActions.Action.NONE)
	assert(ui.world.player.combat.health == 0 and Game.character.inventory == inventory)
	await _helper._dispose(ui)


func test_escape_key_does_not_dismiss_defeat_or_unpause() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.apply_environment_damage(99, "Muerte de prueba")
	await get_tree().process_frame
	assert(ui.level_actions.defeat.visible)
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	ui.level_actions.defeat._input(escape)
	await get_tree().process_frame
	assert(ui.level_actions.defeat.visible and get_tree().paused)
	assert(ui.world.player.is_dead and not ui.level_actions.confirmation.visible)
	assert(not ui.level_actions.abandonment.tray.busy)
	await _helper._dispose(ui)
