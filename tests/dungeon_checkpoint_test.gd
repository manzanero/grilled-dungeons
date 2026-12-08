class_name DungeonCheckpointTest
extends Node

const MENU_SCENE: PackedScene = preload("res://ui/main_menu/main_menu.tscn")
const DUNGEON_SCENE: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")


func _isolate() -> String:
	var original: String = DungeonCheckpoint.default_file_prefix
	DungeonCheckpoint.default_file_prefix = "user://test_checkpoint_%d" % Time.get_ticks_usec()
	return original


func _clean(original: String) -> void:
	var store: DungeonCheckpoint = DungeonCheckpoint.new()
	for slot: int in range(DungeonCheckpoint.SLOT_COUNT + 1):
		for bank: int in range(2):
			var path: String = store._path(slot, bank)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
	DungeonCheckpoint.default_file_prefix = original


func test_four_independent_slots_and_recovery_from_interrupted_write() -> void:
	var original: String = _isolate()
	var store: DungeonCheckpoint = DungeonCheckpoint.new()
	Game.create_character("Exploradora", 5, 1)
	for slot: int in range(5):
		assert(store.read_slot(slot).is_empty())
		Game.character.name = "Guardado %d" % slot
		assert(store.write_slot(slot, DungeonCheckpoint.capture(1, 2)) == OK)
	var reopened: DungeonCheckpoint = DungeonCheckpoint.new()
	var path: String = reopened._path(0, 1)
	assert(path.ends_with(".json"))
	var raw: String = FileAccess.get_file_as_string(path)
	assert(raw.begins_with("{\n  \"generation\": 1,") and raw.contains("\n    \"character\": {"))
	assert(JSON.parse_string(raw).checkpoint.character.name == "Guardado 0")
	assert(reopened.read_slot(0).character.health is int)
	for slot: int in range(5):
		assert(reopened.read_slot(slot).character.name == "Guardado %d" % slot)
	assert(reopened.write_slot(5, DungeonCheckpoint.capture(1, 2)) != OK)
	assert(reopened.write_slot(4, DungeonCheckpoint.capture(1, 99)) != OK)
	assert(reopened.write_slot(4, DungeonCheckpoint.capture(2, 1)) == OK)
	var file: FileAccess = FileAccess.open(reopened._path(4, 0), FileAccess.WRITE)
	file.store_8(0)
	file.close()
	assert(reopened.read_slot(4).level == 1)
	_clean(original)


func test_autosave_precedes_intro_and_manual_slot_preserves_only_the_entry() -> void:
	var original: String = _isolate()
	var tree: SceneTree = get_tree()
	var previous: Node = tree.current_scene
	Game.create_character("Ariadna", 5, 2)
	Game.dungeon_id = 1
	Game.dungeon_variant = 2
	assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD) and Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
	var ui: DungeonUi = DUNGEON_SCENE.instantiate() as DungeonUi
	tree.root.add_child(ui)
	tree.current_scene = ui
	await tree.process_frame
	var actions: LevelActions = ui.level_actions
	var store: DungeonCheckpoint = actions.checkpoint_store
	var initial: Dictionary = store.read_slot(DungeonCheckpoint.AUTO)
	assert(ui.level_intro.visible and initial.variant == 2)
	assert(initial.character.equipment.hand_1 == ObjectCatalog.Objects.MAGIC_SWORD)
	var starting_item: int = ui.world.level.metadata.starting_item
	assert(starting_item == ObjectCatalog.Objects.IRON_AXE and initial.character.equipment.hand_2 == starting_item)
	ui.level_intro.get_ok_button().pressed.emit()
	assert(Game.remove_object(ObjectCatalog.Objects.MAGIC_SWORD))
	Game.character.health = 1
	actions.open_pause_menu()
	actions.pause_menu.save_button.pressed.emit()
	assert(actions.checkpoint_picker.visible and tree.paused)
	assert(actions.checkpoint_picker._slots.size() == 4)
	actions.checkpoint_picker._slots[3].pressed.emit()
	assert(store.read_slot(4) == initial)
	assert(store.read_slot(0) == initial)
	actions.checkpoint_picker._slots[3].pressed.emit()
	assert(actions.checkpoint_confirmation.visible)
	actions.checkpoint_confirmation.get_cancel_button().pressed.emit()
	assert(actions.checkpoint_picker.visible and store.read_slot(4) == initial)
	actions.checkpoint_picker._slots[3].pressed.emit()
	actions.checkpoint_confirmation.get_ok_button().pressed.emit()
	assert(store._latest(4).generation == 2)
	actions.checkpoint_picker.get_cancel_button().pressed.emit()
	assert(actions.pause_menu.visible and tree.paused)
	actions.pause_menu.load_button.pressed.emit()
	assert(actions.checkpoint_picker._slots[0].disabled)
	actions.checkpoint_picker._slots[3].pressed.emit()
	assert(actions.checkpoint_confirmation.visible)
	actions.checkpoint_confirmation.get_ok_button().pressed.emit()
	await tree.scene_changed
	var restored: DungeonUi = tree.current_scene as DungeonUi
	await tree.process_frame
	assert(restored.level_intro.visible and restored.world.level.dungeon_variant == 2)
	assert(Game.character.health == initial.character.health and Game.character.equipment == initial.character.equipment)
	assert(restored.world.player.grid_position == restored.world.level.start_position)
	tree.current_scene = previous
	restored.free()
	_clean(original)


func test_continue_reopens_autosave_from_title() -> void:
	var original: String = _isolate()
	var tree: SceneTree = get_tree()
	var previous: Node = tree.current_scene
	var store: DungeonCheckpoint = DungeonCheckpoint.new()
	Game.create_character("Desde el menú", 5, 1)
	assert(store.write_slot(0, DungeonCheckpoint.capture(2, 1)) == OK)
	assert(store.write_slot(1, DungeonCheckpoint.capture(3, 1)) == OK)
	Game.character = {}
	var menu: MainMenu = MENU_SCENE.instantiate() as MainMenu
	tree.root.add_child(menu)
	tree.current_scene = menu
	assert(not menu.continue_button.disabled and not menu.load_button.disabled)
	menu.load_button.pressed.emit()
	assert(menu._picker.visible and not menu._picker._slots[0].disabled and menu._picker._slots[1].disabled)
	menu._picker.get_cancel_button().pressed.emit()
	menu.continue_button.pressed.emit()
	await tree.scene_changed
	var restored: DungeonUi = tree.current_scene as DungeonUi
	await tree.process_frame
	assert(restored.level_intro.visible and restored.world.level.dungeon_id == 2 and Game.character.name == "Desde el menú")
	assert(store.read_slot(1).level == 3)
	tree.current_scene = previous
	restored.free()
	_clean(original)
