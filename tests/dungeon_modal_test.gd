class_name DungeonModalTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	return helper._fixture()


func _send(modal: DungeonModal, action: StringName) -> void:
	var input: InputEventAction = InputEventAction.new()
	input.action = action
	input.pressed = true
	modal._input(input)


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_all_dungeon_dialogs_use_controls_without_native_windows() -> void:
	var ui: DungeonUi = _fixture()
	var modals: Array[DungeonModal] = [ui.player_hud.object_details, ui.player_hud.ability_details, ui.escape_confirmation, ui.level_actions.confirmation, ui.level_actions.error_dialog, ui.level_actions.defeat, ui.level_actions.abandonment.rolling, ui.level_actions.abandonment.losses, ui.mage_spell_choice.details]
	for modal: DungeonModal in modals:
		assert(modal is Control and modal.find_children("*", "Window", true, false).is_empty())
		assert(not modal.visible and not modal._layer.visible and not modal.is_processing_input())
	await _dispose(ui)


func test_confirmation_traps_focus_and_cancel_releases_its_pause() -> void:
	var ui: DungeonUi = _fixture()
	var modal: DungeonDialog = ui.level_actions.confirmation
	ui.level_actions.request_leave()
	assert(get_tree().paused and modal._layer.visible and modal.get_cancel_button().has_focus())
	_send(modal, &"ui_focus_next")
	assert(modal.get_ok_button().has_focus())
	_send(modal, &"ui_focus_next")
	assert(modal.get_cancel_button().has_focus())
	modal.get_cancel_button().pressed.emit()
	assert(not get_tree().paused and not modal.visible and not modal._layer.visible)
	await _dispose(ui)


func test_inspection_is_read_only_until_an_explicit_action_and_does_not_take_pause() -> void:
	var ui: DungeonUi = _fixture()
	var details: ObjectDetails = ui.player_hud.object_details
	var inventory: Array = Game.character.inventory.duplicate()
	details.show_object(ObjectCatalog.Objects.BOW)
	assert(details.visible and details._layer.visible and details.close_button.has_focus())
	assert(not get_tree().paused)
	_send(details, &"ui_cancel")
	assert(not details.visible and not details._layer.visible and not get_tree().paused)
	assert(Game.character.inventory == inventory)
	await _dispose(ui)
