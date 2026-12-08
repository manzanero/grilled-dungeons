class_name EquipmentSoundTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const ARMOR = ObjectCatalog.Objects.STEEL_ARMOR
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.add_object(ARMOR)
	return ui


func _dispose(ui: DungeonUi) -> void:
	get_tree().paused = false
	await helper._dispose(ui)
	helper.free()


func test_successful_inventory_clicks_play_the_matching_existing_mp3() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	assert(card.object_index == ARMOR)
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(Game.character.equipment.armor == ARMOR)
	assert(ui.player_hud.equipment_sound.playing)
	assert(is_equal_approx(ui.player_hud.equipment_sound.volume_db, -8.0))
	assert(ui.player_hud.equipment_sound.stream.resource_path == "res://resources/sounds/equip.mp3")
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(Game.character.equipment.is_empty())
	assert(ui.player_hud.equipment_sound.playing)
	assert(ui.player_hud.equipment_sound.stream.resource_path == "res://resources/sounds/unequip.mp3")
	assert(is_zero_approx(ui.player_hud.equipment_sound.volume_db))
	await _dispose(ui)


func test_success_returning_no_op_changes_do_not_replay_audio() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud._on_object_equipped(ARMOR, true)
	ui.player_hud.equipment_sound.stop()
	ui.player_hud._on_object_equipped(ARMOR, true)
	assert(not ui.player_hud.equipment_sound.playing)
	ui.player_hud._on_object_equipped(ARMOR, false)
	ui.player_hud.equipment_sound.stop()
	ui.player_hud._on_object_equipped(ARMOR, false)
	assert(not ui.player_hud.equipment_sound.playing)
	await _dispose(ui)


func test_blocked_equipment_changes_stay_silent_and_preserve_equipment() -> void:
	var ui: DungeonUi = _fixture()
	for flag: String in ["is_moving", "is_building", "trap_roll_pending", "ranged_roll_pending"]:
		ui.world.player.set(flag, true)
		ui.player_hud._on_object_equipped(ARMOR, true)
		assert(not ui.player_hud.equipment_sound.playing)
		assert(Game.character.equipment.is_empty())
		ui.world.player.set(flag, false)
	get_tree().paused = true
	ui.player_hud._on_object_equipped(ARMOR, true)
	assert(not ui.player_hud.equipment_sound.playing and Game.character.equipment.is_empty())
	get_tree().paused = false
	await _dispose(ui)


func test_long_press_inspection_never_plays_equip_or_unequip() -> void:
	var ui: DungeonUi = _fixture()
	var card: ObjectCard = ui.player_hud._inventory_cards[1]
	card._on_hold_started()
	card._on_hold_timeout()
	card._on_activation_button_pressed()
	assert(ui.player_hud.object_details.visible)
	assert(ui.player_hud.equipment_sound.stream == null and not ui.player_hud.equipment_sound.playing)
	assert(Game.character.equipment.is_empty())
	await _dispose(ui)


func test_rejected_passive_activation_keeps_error_sound_without_equipment_sound() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS)
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.VAMPIRE_FANGS, true)
	assert((ui.get_node("Log") as Log).error_sound.playing)
	assert(ui.player_hud.equipment_sound.stream == null)
	assert(Game.character.equipment.is_empty())
	await _dispose(ui)


func test_valid_bow_activation_plays_equip_but_automatic_cancel_restoration_is_silent() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	Game.equip_object(ObjectCatalog.Objects.STING_SWORD)
	var before: Dictionary = Game.character.equipment.duplicate()
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.BOW, true)
	assert(ui.world.player.ranged_roll_pending)
	assert(ui.player_hud.equipment_sound.playing)
	assert(ui.player_hud.equipment_sound.stream.resource_path == "res://resources/sounds/equip.mp3")
	ui.player_hud.equipment_sound.stop()
	ui.world.ranged_attack.cancel()
	assert(Game.character.equipment == before)
	assert(not ui.player_hud.equipment_sound.playing)
	await _dispose(ui)


func test_invalid_bow_activation_does_not_play_equipment_sound() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.BOW, true)
	assert(not ui.world.player.ranged_roll_pending)
	assert(ui.player_hud.equipment_sound.stream == null)
	assert(Game.character.equipment.is_empty())
	await _dispose(ui)


func test_consumable_ranged_spell_does_not_play_equipment_sound() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.FIRE_BALL, true)
	assert(ui.world.player.ranged_roll_pending)
	assert(Game.character.equipment.is_empty())
	assert(ui.player_hud.equipment_sound.stream == null)
	await _dispose(ui)


func test_backend_equipment_updates_and_removal_are_silent() -> void:
	var ui: DungeonUi = _fixture()
	assert(Game.equip_object(ARMOR))
	assert(Game.remove_object(ARMOR))
	assert(ui.player_hud.equipment_sound.stream == null)
	await _dispose(ui)


func test_floor_pickup_is_not_an_equipment_action() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.current_cell.room_inventory = [ObjectCatalog.Objects.STING_SWORD]
	ui.world.player.room_inventory_changed.emit(ui.world.player.current_cell)
	var card: ObjectCard = ui.room_hud._room_cards[0]
	card._on_hold_started()
	card._on_activation_button_pressed()
	assert(ObjectCatalog.Objects.STING_SWORD in Game.character.inventory)
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.STING_SWORD)
	assert(ui.player_hud.equipment_sound.stream == null)
	await _dispose(ui)
