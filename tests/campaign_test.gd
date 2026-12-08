class_name CampaignTest
extends Node

const NEW_GAME: PackedScene = preload("res://ui/new_game/new_game.tscn")
const LEVEL: PackedScene = preload("res://assets/level/level.tscn")
const DUNGEON: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")


var _original_preferences: String
var _original_checkpoints: String


func _begin_temporary_storage() -> void:
	_original_preferences = PlayerPreferences.file_path
	_original_checkpoints = DungeonCheckpoint.default_file_prefix
	DungeonCheckpoint.default_file_prefix = "user://qa_campaign_%d" % Time.get_ticks_usec()
	PlayerPreferences.file_path = DungeonCheckpoint.default_file_prefix + ".cfg"
	PlayerPreferences.load_preferences()


func _end_temporary_storage() -> void:
	var store: DungeonCheckpoint = DungeonCheckpoint.new()
	for bank: int in range(2):
		if FileAccess.file_exists(store._path(0, bank)):
			DirAccess.remove_absolute(store._path(0, bank))
	if FileAccess.file_exists(PlayerPreferences.file_path):
		DirAccess.remove_absolute(PlayerPreferences.file_path)
	PlayerPreferences.file_path = _original_preferences
	DungeonCheckpoint.default_file_prefix = _original_checkpoints
	PlayerPreferences.load_preferences()


func test_every_variant_loads_a_complete_level_and_levels_outside_campaign_are_invalid() -> void:
	assert(DungeonDefinition.LEVEL_COUNT == 5)
	assert(DungeonDefinition.variants_for_level(1) == [1, 2])
	assert(DungeonDefinition.variants_for_level(0).is_empty() and DungeonDefinition.variants_for_level(6).is_empty())
	assert(DungeonDefinition.load_dungeon(1, 999).is_empty())
	for id: int in range(1, 6):
		var variants: Array[int] = DungeonDefinition.variants_for_level(id)
		assert(not variants.is_empty())
		for variant: int in variants:
			var level: Level = LEVEL.instantiate() as Level
			add_child(level)
			assert(level.initialize(id, variant) and level.cells.size() == 100)
			assert(level.dungeon_id == id and level.dungeon_variant == variant)
			assert(level.cells[level.start_position].is_start and level.cells[level.exit_position].is_exit)
			level.free()


func test_new_campaign_starts_at_one_and_completes_levels_in_order_before_returning_to_menu() -> void:
	_begin_temporary_storage()
	var tree: SceneTree = get_tree()
	var previous_scene: Node = tree.current_scene
	var setup: NewGame = NEW_GAME.instantiate() as NewGame
	Game.dungeon_id = 5
	Game.dungeon_variant = 1
	tree.root.add_child(setup)
	tree.current_scene = setup
	assert(setup.get_node_or_null("%DungeonGrid") == null)
	setup.name_input.text = "Exploradora"
	setup.start_button.pressed.emit()
	await tree.scene_changed
	for id: int in range(1, 6):
		var ui: DungeonUi = tree.current_scene as DungeonUi
		assert(ui != null and Game.dungeon_id == id and ui.world.level.dungeon_id == id)
		assert(Game.dungeon_variant in DungeonDefinition.variants_for_level(id))
		assert(Game.character.name == "Exploradora" and not Game.has_object(ObjectCatalog.Objects.RING))
		await tree.process_frame
		var intro: DungeonIntro = ui.level_intro
		assert(intro != null and intro.visible and tree.paused)
		assert(intro.title == "Mazmorra %d" % id and intro.item_card.object_index == ui.world.level.metadata.starting_item)
		assert(not ui.world.player.move_to_adjacent(Vector2i.UP))
		var inventory: Array = Game.character.inventory.duplicate()
		intro.item_card._on_hold_started()
		intro.item_card.activation_button.pressed.emit()
		assert(intro.item_details.visible and Game.character.inventory == inventory)
		intro.item_details.close_button.pressed.emit()
		intro.get_ok_button().pressed.emit()
		if ui.dungeon_guide.visible:
			ui.dungeon_guide.get_cancel_button().pressed.emit()
		assert(not intro.visible and not tree.paused)
		if id == 1:
			assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD) and Game.equip_object(ObjectCatalog.Objects.MAGIC_SWORD))
			Game.character.health = 7
			Game.character.max_health = 11
			Game.character.ring_health_bonus = 1
		else:
			assert(Game.has_object(ObjectCatalog.Objects.MAGIC_SWORD))
			assert(Game.character.equipment.values().has(ObjectCatalog.Objects.MAGIC_SWORD))
			assert(Game.character.health == 6 and Game.character.max_health == 10)
		var player: Player = ui.world.player
		var exit_cell: Cell = ui.world.level.cells[ui.world.level.exit_position]
		player.current_cell = exit_cell
		player.global_position = exit_cell.global_position
		Game.character.has_ring = true
		player._resolve_arrival_contents(false)
		assert(not ui._completion_pending) # A living dragon still blocks completion.
		exit_cell.dragon_cleared = true
		player._resolve_arrival_contents(false)
		assert(player.is_completed and ui._completion_pending)
		player.dungeon_completed.emit() # Reentrant completion must not skip a level.
		await tree.scene_changed
	assert(tree.current_scene.scene_file_path == DungeonUi.MAIN_MENU_PATH and Game.dungeon_id == 5)
	var menu: Node = tree.current_scene
	tree.current_scene = previous_scene
	menu.free()
	_end_temporary_storage()
	Game.dungeon_id = 1
	Game.dungeon_variant = 1


func test_mage_choice_waits_for_the_intro_to_close() -> void:
	_begin_temporary_storage()
	var tree: SceneTree = get_tree()
	var previous_scene: Node = tree.current_scene
	Game.create_character("Mago", 8, 1)
	Game.dungeon_id = 1
	Game.dungeon_variant = 1
	var ui: DungeonUi = DUNGEON.instantiate() as DungeonUi
	tree.root.add_child(ui)
	tree.current_scene = ui
	await tree.process_frame
	assert(ui.level_intro.visible and tree.paused and not ui.mage_spell_choice.pending)
	ui.level_intro.get_ok_button().pressed.emit()
	assert(not ui.level_intro.visible and tree.paused and ui.mage_spell_choice.pending)
	assert(ui.mage_spell_choice.choose(ui.mage_spell_choice.options[0]))
	assert(not tree.paused)
	tree.current_scene = previous_scene
	ui.free()
	_end_temporary_storage()


func test_restarting_keeps_the_chosen_variant() -> void:
	_begin_temporary_storage()
	var tree: SceneTree = get_tree()
	var previous_scene: Node = tree.current_scene
	Game.create_character("Exploradora", 5, 1)
	Game.dungeon_id = 1
	Game.dungeon_variant = 2
	var ui: DungeonUi = DUNGEON.instantiate() as DungeonUi
	tree.root.add_child(ui)
	tree.current_scene = ui
	var first_grid: String = ui.world.level.metadata.grid
	assert(ui.world.level.dungeon_variant == 2)
	ui.level_actions.abandonment.completed = true
	ui.level_actions._perform_action(LevelActions.Action.RESTART)
	await tree.scene_changed
	var restarted: DungeonUi = tree.current_scene as DungeonUi
	assert(restarted != null and restarted.world.level.dungeon_variant == 2 and Game.dungeon_variant == 2)
	assert(restarted.world.level.metadata.grid == first_grid)
	await tree.process_frame
	assert(restarted.level_intro.visible and tree.paused)
	restarted.level_intro.get_ok_button().pressed.emit()
	assert(not tree.paused)
	tree.current_scene = previous_scene
	restarted.free()
	_end_temporary_storage()
	Game.dungeon_variant = 1
