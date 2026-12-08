class_name EncounterRangedOpeningTest
extends Node
## Ranged attacks are allowed at room center or preview, never in active combat.

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	return helper._fixture()


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func _begin(ui: DungeonUi) -> Cell:
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(100.0)
	assert(ui.world.player.combat.active and not ui.world.player.combat.round_pending)
	return target


func _preview(ui: DungeonUi, monster: bool = true) -> Cell:
	var level: Level = ui.world.level
	for entry: Dictionary in level.metadata.monsters.values():
		entry.index = 1
		entry.count = 0
		entry.used = 0
		entry.killed = 0
	level.metadata.monsters[7].count = 2
	level.metadata.rooms[6].index = 4
	level.metadata.rooms[6].content = RoomCatalog.RoomContent.MONSTER if monster else RoomCatalog.RoomContent.EMPTY
	level.metadata.rooms[6].count = 2
	level.metadata.rooms[6].used = 0
	level.metadata.rooms[6].consumed = 0
	var target: Cell = level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.initialize(4, 0, false)
	ui.world.construction.begin(Vector2i.UP)
	ui.world.player._process(100.0)
	helper._deliver(ui.player_dice_tray, [3, 3])
	if monster:
		helper._deliver(ui.player_dice_tray, [3, 4])
	assert(ui.world.player.is_building and not ui.world.player.is_moving)
	assert(is_instance_valid(ui.world.construction.preview) and not target.is_revealed)
	return target


func _hands() -> Dictionary:
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD))
	return Game.character.equipment.duplicate()


func test_all_ranged_items_are_rejected_in_combat_even_before_round_one() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.FIRE_BALL, ObjectCatalog.Objects.BOMB, ObjectCatalog.Objects.ICE_STAFF]:
		Game.add_object(index)
	var target: Cell = _begin(ui)
	var inventory: Array = Game.character.inventory.duplicate()
	var equipment: Dictionary = Game.character.equipment.duplicate()
	for index: int in inventory:
		assert(not ui.world.ranged_attack.can_use(index, target))
		assert(not ui.world.ranged_attack.try_use(index))
	assert(Game.character.inventory == inventory and Game.character.equipment == equipment)
	assert(not ui.world.player.ranged_roll_pending and not ui.player_dice_tray.busy)
	assert(ui.world.player.combat.enemy_health == 12 and ui.world.player.combat.round_number == 0)
	await _dispose(ui)


func test_hud_cannot_borrow_hands_or_play_equip_for_rejected_combat_shot() -> void:
	var ui: DungeonUi = _fixture()
	var original: Dictionary = _hands()
	_begin(ui)
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.BOW, true)
	assert(Game.character.equipment == original and ui.player_hud.equipment_sound.stream == null)
	assert(not ui.world.player.ranged_roll_pending)
	await _dispose(ui)


func test_retreat_must_finish_at_previous_center_before_shooting_again() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = _begin(ui)
	assert(player.request_escape())
	ui.escape_confirmation.confirmed.emit()
	assert(player.is_moving and not player.combat.active)
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	player._process(100.0)
	assert(player.is_at_room_center())
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	await _dispose(ui)


func test_preview_hud_commits_exact_shown_room_and_monster_before_attack_dice() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _preview(ui)
	var shown: MonsterCatalog.MonsterDefinition = ui.world.construction.preview.monster
	var rotation: int = ui.world.construction.preview.quarter_rotation
	var midpoint: Vector3 = ui.world.player.global_position
	var rolls: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void: rolls[0] += 1)
	ui.player_hud._refresh_equipment_access()
	var bow: ObjectCard = ui.player_hud._inventory_cards[0]
	assert(not bow.activation_locked and not Game.can_change_equipment())
	bow._on_hold_started()
	bow._on_activation_button_pressed()
	assert(target.is_revealed and target.monster == shown and target.quarter_rotation == rotation)
	assert(ui.world.construction.preview == null and not ui.world.player.is_building)
	assert(ui.world.player.global_position == midpoint and ui.world.player.ranged_roll_pending)
	assert(not ui.world.player.combat.active and ui.player_dice_tray._count == 1 and rolls[0] == 1)
	assert(ui.world.level.metadata.rooms[6].used == 1 and ui.world.level.metadata.rooms[6].consumed == 1)
	assert(ui.world.level.metadata.monsters[7].used == 1)
	await _dispose(ui)


func test_preview_survivor_starts_round_automatically_and_restores_hands_after_it() -> void:
	var ui: DungeonUi = _fixture()
	var original: Dictionary = _hands()
	var target: Cell = _preview(ui)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	helper._deliver(ui.player_dice_tray, [2])
	ui.world.player._process(100.0)
	assert(target.monster_health == 10)
	assert(ui.world.player.combat.active and ui.world.player.combat.round_pending)
	assert(ui.world.player.combat.round_number == 0 and ui.player_dice_tray._count == 2)
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.BOW)
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	helper._deliver(ui.player_dice_tray, [6, 5])
	helper._deliver(ui.enemy_dice_tray, [1, 1])
	assert(ui.world.player.combat.round_number == 1 and Game.character.equipment == original)
	assert(ui.world.level.metadata.rooms[6].used == 1 and ui.world.level.metadata.monsters[7].used == 1)
	await _dispose(ui)


func test_lethal_preview_spell_consumes_once_returns_to_center_and_opens_loot() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = _preview(ui)
	var rounds: Array[int] = [0]
	ui.world.player.combat.round_requested.connect(func() -> void: rounds[0] += 1)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	helper._deliver(ui.player_dice_tray, [6, 6, 6])
	assert(target.get_encounter() == null and rounds[0] == 0 and ui.world.player.is_moving)
	assert(not Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(ui.world.level.metadata.monsters[7].killed == 1)
	ui.world.player._process(100.0)
	ui.world.ranged_attack._process(0.0)
	await get_tree().create_timer(0.04).timeout
	assert(ui.world.player.is_at_room_center() and ui.world.player.chest_roll_pending)
	assert(ui.world.player.ranged_loot_cell == target and ui.player_dice_tray._count == 2)
	await _dispose(ui)


func test_empty_preview_rejection_preserves_preview_quotas_inventory_and_position() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _preview(ui, false)
	var preview: Cell = ui.world.construction.preview
	var position: Vector3 = ui.world.player.global_position
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(ui.world.construction.preview == preview and ui.world.player.is_building)
	assert(not target.is_revealed and ui.world.player.global_position == position)
	assert(ui.world.level.metadata.rooms[6].used == 0 and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_rotation_pause_and_pending_actions_do_not_commit_or_consume_spell() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = _preview(ui)
	ui.world.construction.preview.is_rotating = true
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	ui.world.construction.preview.is_rotating = false
	get_tree().paused = true
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	get_tree().paused = false
	ui.world.player.trap_roll_pending = true
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	ui.world.player.trap_roll_pending = false
	assert(not target.is_revealed and ui.world.player.is_building)
	assert(Game.has_object(ObjectCatalog.Objects.FIRE_BALL) and ui.world.level.metadata.rooms[6].used == 0)
	await _dispose(ui)


func test_cancelled_preview_attack_keeps_room_returns_player_and_restores_hands() -> void:
	var ui: DungeonUi = _fixture()
	var original: Dictionary = _hands()
	var target: Cell = _preview(ui)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	ui.world.ranged_attack.cancel()
	ui.world.player._process(100.0)
	assert(ui.world.player.is_at_room_center() and target.is_revealed and not ui.world.player.is_building)
	assert(Game.character.equipment == original and ui.world.level.metadata.rooms[6].used == 1)
	helper._deliver(ui.player_dice_tray, [6])
	assert(not ui.world.player.combat.active and target.get_encounter_health() == 12)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	await _dispose(ui)


func test_commit_callbacks_cannot_double_fire_or_count_same_preview_twice() -> void:
	var ui: DungeonUi = _fixture()
	_preview(ui)
	var reentered: Array[bool] = []
	ui.world.construction.cell_built.connect(func(_cell: Cell) -> void:
		reentered.append(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.BOW))
	assert(reentered == [false] and ui.world.level.metadata.rooms[6].used == 1)
	assert(ui.world.level.metadata.monsters[7].used == 1)
	await _dispose(ui)


func test_cancellation_during_commit_callback_does_not_start_or_spend_attack() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = _preview(ui)
	ui.world.construction.cell_built.connect(func(_cell: Cell) -> void: ui.world.ranged_attack.cancel())
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(target.is_revealed and not ui.world.player.ranged_roll_pending and not ui.player_dice_tray.busy)
	assert(Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	ui.world.player._process(100.0)
	assert(ui.world.player.is_at_room_center())
	await _dispose(ui)


func test_changed_preview_monster_or_health_invalidates_result_without_consumption() -> void:
	for change: int in range(2):
		var ui: DungeonUi = _fixture()
		Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
		var target: Cell = _preview(ui)
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
		if change == 0:
			target.monster = MonsterCatalog.get_by_index(1)
		else:
			target.monster_health = 9
		helper._deliver(ui.player_dice_tray, [6, 6, 6])
		assert(Game.has_object(ObjectCatalog.Objects.FIRE_BALL) and not ui.world.player.ranged_roll_pending)
		assert(target.get_encounter() != null and not ui.world.player.combat.active)
		await _dispose(ui)


func test_non_ranged_equipment_stays_locked_in_preview() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	_preview(ui)
	ui.player_hud._refresh_equipment_access()
	assert(not ui.player_hud._inventory_cards[0].activation_locked)
	assert(ui.player_hud._inventory_cards[1].activation_locked)
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.STING_SWORD, true)
	assert(Game.character.equipment.is_empty() and ui.world.player.is_building)
	await _dispose(ui)
