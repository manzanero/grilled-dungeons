class_name TalkingBootsTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const BOOTS = ObjectCatalog.Objects.TALKING_BOOTS
var _helper: RangedAttackTest


func _fixture(equipped: bool = true) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	ui.world.player._visited_cells.assign([ui.world.player.current_cell])
	assert(Game.add_object(BOOTS))
	if equipped:
		assert(Game.equip_object(BOOTS))
	return ui


func test_four_traps_are_ignored_on_every_entry_without_dice_damage_or_quota_changes() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPRING_TRAP, RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.BLADE_TRAP, RoomCatalog.RoomContent.FIRE_TRAP]:
		var ui: DungeonUi = _fixture()
		assert(Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT))
		var player: Player = ui.world.player
		var cell: Cell = player.level.cells[player.grid_position + Vector2i.UP]
		cell.room_content = content
		var rooms: Dictionary = ui.world.level.metadata.rooms.duplicate(true)
		var rolls: Array[int] = [0]
		ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
		for visit: int in range(2):
			assert(player.move_to_adjacent(Vector2i.UP))
			player._process(10.0)
			assert(player.combat.health == 99 and not player.trap_roll_pending)
			assert(rolls[0] == 0 and not ui.luck_pendant.pending)
			assert(cell.room_content == content and BOOTS in Game.character.inventory)
			assert(Game.character.equipment.shoes == BOOTS)
			assert(ui.world.level.metadata.rooms == rooms)
			assert(player.environment_message.contains("Botas parlantes"))
			assert(player.move_to_adjacent(Vector2i.DOWN))
			player._process(10.0)
		await _dispose(ui)


func test_inventory_only_unequipping_and_replacement_with_sandals_remove_protection() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture(mode != 0)
		if mode == 1:
			assert(Game.unequip_object(BOOTS))
		elif mode == 2:
			assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
			assert(Game.character.equipment.shoes == ObjectCatalog.Objects.MAGIC_SANDALS)
		var player: Player = ui.world.player
		player.level.cells[player.grid_position + Vector2i.UP].room_content = RoomCatalog.RoomContent.SPRING_TRAP
		assert(player.move_to_adjacent(Vector2i.UP))
		player._process(10.0)
		assert(player.trap_roll_pending and not Game.equip_object(BOOTS))
		_helper._deliver(ui.player_dice_tray, [1])
		assert(player.combat.health == 98 and BOOTS in Game.character.inventory)
		await _dispose(ui)


func test_gas_acid_vines_and_pit_still_apply_their_normal_effects() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.GAS_HAZARD, RoomCatalog.RoomContent.ACID_FOG_HAZARD, RoomCatalog.RoomContent.VINES, RoomCatalog.RoomContent.PIT]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		player.level.cells[player.grid_position + Vector2i.UP].room_content = content
		assert(player.move_to_adjacent(Vector2i.UP))
		player._process(10.0)
		if RoomCatalog.requires_environment_roll(content):
			assert(player.trap_roll_pending)
			_helper._deliver(ui.player_dice_tray, [1])
		var expected: int = 99 - RoomCatalog.environment_damage(content, 1)
		assert(player.combat.health == expected)
		assert(BOOTS in Game.character.inventory and Game.character.equipment.shoes == BOOTS)
		await _dispose(ui)


func test_real_rockfall_still_collapses_retreats_and_rolls_direct_damage() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var origin: Cell = player.current_cell
	var cell: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.room_roll = 10
	player.level.metadata.rooms[10].count = 2
	player.level.metadata.rooms[10].used = 1
	player.level.metadata.rooms[10].consumed = 0
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(10.0)
	assert(player.open_chest())
	_helper._deliver(ui.player_dice_tray, [1, 1])
	assert(cell.is_rockfall and player.is_moving)
	player._process(10.0)
	await get_tree().create_timer(0.05).timeout
	assert(player.current_cell == origin and player.trap_roll_pending)
	_helper._deliver(ui.player_dice_tray, [5])
	assert(player.combat.health == 94 and BOOTS in Game.character.inventory)
	await _dispose(ui)


func test_monster_crossing_trap_is_not_protected_by_player_boots() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var landing: Cell = player.level.cells[player.grid_position + Vector2i.UP]
	landing.room_content = RoomCatalog.RoomContent.SPRING_TRAP
	var source: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(source.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	_helper._deliver(ui.player_dice_tray, [1])
	for attempt: int in range(100):
		if ui.world.ranged_attack.traversal._rolling:
			break
		await get_tree().create_timer(0.01).timeout
	assert(ui.world.ranged_attack.traversal._rolling)
	_helper._deliver(ui.enemy_dice_tray, [1])
	for attempt: int in range(100):
		if not ui.world.ranged_attack.traversal.busy:
			break
		await get_tree().create_timer(0.01).timeout
	player._process(10.0)
	assert(player.combat.enemy_health == 10 and player.combat.health == 99)
	assert(landing.room_content == RoomCatalog.RoomContent.SPRING_TRAP)
	await _dispose(ui)


func test_details_explicitly_list_every_excluded_danger() -> void:
	var ui: DungeonUi = _fixture()
	ui.player_hud.object_details.show_object(BOOTS)
	var description: String = ui.player_hud.object_details.description.text
	assert(description.contains("No protegen"))
	for danger: String in ["foso", "gas", "niebla ácida", "enredaderas", "derrumbes"]:
		assert(description.contains(danger))
	assert(not ObjectCatalog.get_object_by_index(BOOTS).consumable)
	ui.player_hud.object_details.close_details()
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
