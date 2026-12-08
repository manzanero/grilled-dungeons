class_name MageAbilityTest
extends Node

const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")
const CHOICE: PackedScene = preload("res://ui/dungeon_ui/mage_spell_choice.tscn")


func _spells() -> Array[int]:
	var result: Array[int] = []
	for index: int in ObjectCatalog.object_data:
		if ObjectCatalog.get_object_by_index(index).is_magic:
			result.append(index)
	return result


func _fixture(owned: Array[int] = [], archetype: int = 8) -> DungeonUi:
	Game.create_character("Mago", archetype, 1)
	Game.dungeon_id = 1
	for index: int in owned:
		assert(Game.add_object(index))
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	await get_tree().process_frame
	return ui


func _dispose(ui: DungeonUi) -> void:
	ui.free()
	get_tree().paused = false
	await get_tree().create_timer(0.7).timeout
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	for child: Node in music.get_children():
		(child as AudioStreamPlayer).stop()


func test_automatically_offers_three_distinct_unowned_spells_after_starting_item() -> void:
	var ui: DungeonUi = await _fixture([ObjectCatalog.Objects.FIRE_BALL])
	var choice: MageSpellChoice = ui.mage_spell_choice
	assert(choice.pending and choice.visible and get_tree().paused)
	assert(choice.options.size() == 3)
	var starting_item: int = int(ui.world.level.metadata.get("starting_item", -1))
	var seen: Array[int] = []
	for index: int in choice.options:
		assert(ObjectCatalog.get_object_by_index(index).is_magic)
		assert(not Game.has_object(index) and index != starting_item and index not in seen)
		seen.append(index)
	assert(not ui.world.player.move_to_adjacent(Vector2i.UP))
	assert(not Game.can_change_equipment() and not ui.player_dice_tray.busy)
	assert(not bool(Game.character.mage_spell_chosen))
	await _dispose(ui)


func test_choice_adds_exactly_one_without_casting_equipping_or_mutating_stats() -> void:
	var ui: DungeonUi = await _fixture()
	var options: Array[int] = ui.mage_spell_choice.options.duplicate()
	var count: int = Game.character.inventory.size()
	var health: int = Game.character.health
	var equipment: Dictionary = Game.character.equipment.duplicate()
	assert(ui.mage_spell_choice.choose(options[1]))
	assert(Game.character.inventory.size() == count + 1 and Game.has_object(options[1]))
	assert(not Game.has_object(options[0]) and not Game.has_object(options[2]))
	assert(Game.character.equipment == equipment and Game.character.health == health)
	assert(bool(Game.character.mage_spell_chosen) and not get_tree().paused)
	assert(not ui.mage_spell_choice.pending and not ui.mage_spell_choice.visible)
	assert(not ui.player_dice_tray.busy and not ui.world.player.ranged_roll_pending)
	assert(not ui.mage_spell_choice.choose(options[2]))
	ui.mage_spell_choice.start()
	assert(not ui.mage_spell_choice.pending and Game.character.inventory.size() == count + 1)
	await _dispose(ui)


func test_card_click_and_choose_button_select_their_offered_spell() -> void:
	for card_click: bool in [false, true]:
		var ui: DungeonUi = await _fixture()
		var index: int = ui.mage_spell_choice.options[0]
		if card_click:
			var card: ObjectCard = ui.mage_spell_choice.slots.get_child(0).get_node("Card") as ObjectCard
			card._on_hold_started()
			card._on_activation_button_pressed()
		else:
			(ui.mage_spell_choice.slots.get_child(0).get_node("Choose") as Button).pressed.emit()
		assert(Game.has_object(index) and bool(Game.character.mage_spell_chosen))
		assert(not get_tree().paused)
		await _dispose(ui)


func test_esc_reopening_and_panel_recreation_keep_same_options_without_refilling() -> void:
	var ui: DungeonUi = await _fixture()
	var options: Array[int] = ui.mage_spell_choice.options.duplicate()
	var escape: InputEventAction = InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	ui.mage_spell_choice._unhandled_key_input(escape)
	assert(ui.mage_spell_choice.pending and get_tree().paused)
	ui.mage_spell_choice.hide()
	ui.mage_spell_choice.start()
	assert(ui.mage_spell_choice.visible and ui.mage_spell_choice.options == options)
	ui.mage_spell_choice.free()
	assert(not get_tree().paused)
	ui.mage_spell_choice = CHOICE.instantiate() as MageSpellChoice
	ui.add_child(ui.mage_spell_choice)
	ui.mage_spell_choice.bind_player(ui.world.player)
	ui.mage_spell_choice.start()
	assert(ui.mage_spell_choice.pending and ui.mage_spell_choice.options == options)
	assert(ui.mage_spell_choice.choose(options[0]))
	await _dispose(ui)


func test_one_two_or_zero_remaining_spells_show_only_available_choices() -> void:
	for remaining: int in range(3):
		var owned: Array[int] = _spells()
		for index: int in range(remaining):
			owned.pop_back()
		var ui: DungeonUi = await _fixture(owned)
		var available: Array[int] = Game.mage_spell_candidates()
		if available.is_empty():
			assert(not ui.mage_spell_choice.pending and not get_tree().paused)
			assert(bool(Game.character.mage_spell_chosen))
		else:
			assert(ui.mage_spell_choice.options.size() == available.size())
			for index: int in ui.mage_spell_choice.options:
				assert(index in available)
			assert(ui.mage_spell_choice.choose(ui.mage_spell_choice.options[0]))
		await _dispose(ui)


func test_full_inventory_defers_without_deadlock_then_keeps_same_offers() -> void:
	var owned: Array[int] = []
	for index: int in ObjectCatalog.object_data:
		if not ObjectCatalog.get_object_by_index(index).is_magic and index not in [ObjectCatalog.Objects.ROCK_TRAP, ObjectCatalog.Objects.LOYAL_BEAR, ObjectCatalog.Objects.RING]:
			owned.append(index)
		if owned.size() == Game.INVENTORY_CAPACITY:
			break
	var ui: DungeonUi = await _fixture(owned)
	assert(not get_tree().paused and not ui.mage_spell_choice.pending)
	assert(not bool(Game.character.mage_spell_chosen))
	var options: Array[int] = []
	options.assign(Game.character.mage_spell_options)
	assert(options.size() == 3)
	assert(ui.world.player.drop_object(owned[0]))
	await get_tree().process_frame
	assert(ui.mage_spell_choice.pending and get_tree().paused)
	assert(ui.mage_spell_choice.options == options)
	assert(ui.mage_spell_choice.choose(options[0]))
	assert(Game.character.inventory.size() == Game.INVENTORY_CAPACITY)
	await _dispose(ui)


func test_invalid_or_newly_owned_offer_does_not_spend_or_duplicate() -> void:
	var ui: DungeonUi = await _fixture()
	var options: Array[int] = ui.mage_spell_choice.options.duplicate()
	assert(not ui.mage_spell_choice.choose(ObjectCatalog.Objects.BOW))
	assert(not bool(Game.character.mage_spell_chosen) and get_tree().paused)
	assert(Game.add_object(options[0]))
	var count: int = Game.character.inventory.size()
	assert(not ui.mage_spell_choice.choose(options[0]))
	assert(Game.character.inventory.size() == count and not bool(Game.character.mage_spell_chosen))
	assert(ui.mage_spell_choice.choose(options[1]))
	await _dispose(ui)


func test_inspection_is_read_only_and_suppresses_card_release_selection() -> void:
	var ui: DungeonUi = await _fixture()
	var card: ObjectCard = ui.mage_spell_choice.slots.get_child(0).get_node("Card") as ObjectCard
	var index: int = ui.mage_spell_choice.options[0]
	card._on_hold_started()
	card._on_hold_timeout()
	card._on_activation_button_pressed()
	assert(ui.mage_spell_choice.details.visible and not Game.has_object(index))
	assert(not bool(Game.character.mage_spell_chosen) and ui.mage_spell_choice.pending)
	assert(ui.mage_spell_choice.details.description.text == ObjectCatalog.get_object_by_index(index).description)
	assert(not ui.mage_spell_choice.choose(index))
	ui.mage_spell_choice.details.close_details()
	assert(ui.mage_spell_choice.choose(index))
	await _dispose(ui)


func test_reentrant_inventory_callback_cannot_grant_a_second_spell() -> void:
	var ui: DungeonUi = await _fixture()
	var options: Array[int] = ui.mage_spell_choice.options.duplicate()
	var callback: Callable = func() -> void:
		assert(bool(Game.character.mage_spell_chosen))
		assert(not ui.mage_spell_choice.choose(options[1]))
	Game.events.inventory_changed.connect(callback)
	assert(ui.mage_spell_choice.choose(options[0]))
	Game.events.inventory_changed.disconnect(callback)
	assert(Game.has_object(options[0]) and not Game.has_object(options[1]))
	await _dispose(ui)


func test_external_pause_is_not_released_or_owned_and_choice_waits_until_resume() -> void:
	get_tree().paused = true
	var ui: DungeonUi = await _fixture()
	assert(not ui.mage_spell_choice.pending and get_tree().paused)
	ui.mage_spell_choice.free()
	assert(get_tree().paused)
	get_tree().paused = false
	await _dispose(ui)


func test_other_archetypes_never_receive_choice_or_pause() -> void:
	for archetype: int in [0, 6, 7, 10]:
		var ui: DungeonUi = await _fixture([], archetype)
		assert(not ui.mage_spell_choice.pending and not get_tree().paused)
		assert(not bool(Game.character.mage_spell_chosen))
		await _dispose(ui)


func test_new_dungeon_resets_selection_and_excludes_previous_chosen_spell() -> void:
	var ui: DungeonUi = await _fixture()
	var chosen: int = ui.mage_spell_choice.options[0]
	assert(ui.mage_spell_choice.choose(chosen))
	Game.character = ui.level_actions.abandonment.restart_character()
	var second: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(second)
	await get_tree().process_frame
	assert(second.mage_spell_choice.pending and not bool(Game.character.mage_spell_chosen))
	assert(chosen not in second.mage_spell_choice.options and Game.has_object(chosen))
	second.free()
	assert(not get_tree().paused)
	await _dispose(ui)


func test_portrait_after_selection_only_explains_and_never_grants_more() -> void:
	var ui: DungeonUi = await _fixture()
	assert(ui.mage_spell_choice.choose(ui.mage_spell_choice.options[0]))
	var inventory: Array = Game.character.inventory.duplicate()
	ui.player_hud._on_character_pressed()
	assert((ui.get_node("Log") as Log).error_sound.playing)
	assert(Game.character.inventory == inventory and not ui.mage_spell_choice.pending)
	(ui.get_node("Log") as Log).error_sound.stop()
	ui.player_hud._character_holding = true
	ui.player_hud._on_character_hold_timeout()
	ui.player_hud._on_character_pressed()
	assert(ui.player_hud.ability_details.visible and Game.character.inventory == inventory)
	assert(not (ui.get_node("Log") as Log).error_sound.playing)
	await _dispose(ui)
