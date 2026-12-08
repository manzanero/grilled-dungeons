class_name ActionSoundsTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest
var heard: Array[StringName] = []


func _fixture() -> DungeonUi:
	heard.clear()
	helper = HELPERS.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	ui.world.player.combat.health = 40
	ui.world.action_sounds.played.connect(func(kind: StringName) -> void: heard.append(kind))
	return ui


func _dispose(ui: DungeonUi) -> void:
	get_tree().paused = false
	await helper._dispose(ui)
	helper.free()


func _click_event() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func test_existing_streams_are_bound_once_and_idle_refreshes_are_silent() -> void:
	var ui: DungeonUi = _fixture()
	var sources: Dictionary = {&"object_move": "unequip", &"magic": "magic", &"potion": "potion", &"ring": "ring", &"fall": "fall", &"rocks": "rocks"}
	assert(ui.world.action_sounds.sounds.size() == 6)
	for kind: StringName in sources:
		var sound: AudioStreamPlayer = ui.world.action_sounds.sounds[kind]
		assert(sound.stream.resource_path == "res://resources/sounds/%s.mp3" % sources[kind])
		assert(sound.playback_type == AudioServer.PLAYBACK_TYPE_STREAM and not sound.playing)
	for attempt: int in range(3):
		Game.events.stats_changed.emit()
		Game.events.inventory_changed.emit()
		ui.room_hud._refresh()
	assert(heard.is_empty())
	await _dispose(ui)


func test_footsteps_follow_player_walking_and_pause() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var footsteps: AudioStreamPlayer = ui.world.action_sounds.footsteps
	assert((footsteps.stream as AudioStreamMP3).loop and not footsteps.playing)
	assert(player.move_to_adjacent(Vector2i.RIGHT))
	assert(footsteps.playing and not footsteps.stream_paused)
	get_tree().paused = true
	assert(footsteps.stream_paused)
	get_tree().paused = false
	assert(not footsteps.stream_paused and footsteps.playing)
	player._process(2.0)
	assert(not player.is_moving and not footsteps.playing)
	await _dispose(ui)


func test_footsteps_stop_for_monster_environment_roll_and_cancel() -> void:
	var ui: DungeonUi = _fixture()
	var ranged: RangedAttack = ui.world.ranged_attack
	var base: Vector2i = RangedAttackTest.ORIGIN
	var source: Cell = helper._monster(ui, base + Vector2i.UP * 3)
	var trap: Cell = ui.world.level.cells[base + Vector2i.UP * 2]
	var landing: Cell = ui.world.level.cells[base + Vector2i.UP]
	trap.room_content = RoomCatalog.RoomContent.PIT
	var footsteps: AudioStreamPlayer = ui.world.action_sounds.footsteps
	ranged.traversal.begin(source, landing, source.get_encounter_health())
	assert(trap.is_monster_walking and footsteps.playing)
	await trap.monster_walk_finished
	assert(not trap.is_monster_walking and not footsteps.playing)
	await get_tree().process_frame
	assert(ui.enemy_dice_tray.busy and not footsteps.playing)
	ranged.monster_walk_speed = 10.0
	helper._deliver(ui.enemy_dice_tray, [6])
	await get_tree().process_frame
	assert(landing.is_monster_walking and footsteps.playing)
	ranged.traversal.cancel()
	assert(not landing.is_monster_walking and not footsteps.playing)
	await _dispose(ui)


func test_dropping_and_collecting_play_one_move_effect_each_without_equipment_audio() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	assert(ui.world.player.drop_object(ObjectCatalog.Objects.STING_SWORD))
	assert(heard == [&"object_move"])
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.STING_SWORD))
	assert(heard == [&"object_move", &"object_move"])
	assert(ui.world.action_sounds.sounds[&"object_move"].playing)
	assert(ui.player_hud.equipment_sound.stream == null)
	await _dispose(ui)


func test_manual_bear_discard_sounds_but_failed_or_automatic_release_does_not() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	assert(ui.world.player.drop_object(ObjectCatalog.Objects.LOYAL_BEAR))
	assert(heard == [&"object_move"] and ui.world.player.current_cell.room_inventory.is_empty())
	assert(not ui.world.player.drop_object(ObjectCatalog.Objects.LOYAL_BEAR))
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	Game.release_bear()
	assert(heard == [&"object_move"])
	await _dispose(ui)


func test_chest_loot_falls_once_and_late_results_or_inspection_do_not_repeat_sound() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(ui.world.player.open_chest())
	helper._deliver(ui.player_dice_tray, [2, 4])
	assert(heard == [&"object_move"])
	helper._deliver(ui.player_dice_tray, [2, 4])
	ui.room_hud.object_details.show_room_object(ObjectCatalog.Objects.RUSTY_ARMOR, ui.world.player.current_cell)
	assert(heard == [&"object_move"])
	await _dispose(ui)


func test_health_potion_sounds_before_dice_once_per_drink_not_on_healing_or_rejection() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.HEALTH_POTION)
	ui.world.player.combat.health = 99
	assert(not ui.world.player.health_potion.try_use() and heard.is_empty())
	ui.world.player.combat.health = 40
	var rolls: Array[int] = [0]
	ui.player_dice_tray.roll_started.connect(func() -> void:
		rolls[0] += 1
		assert(heard.size() == rolls[0] and heard.back() == &"potion")
	)
	assert(ui.world.player.health_potion.try_use())
	assert(heard == [&"potion"] and ui.world.player.combat.health == 40)
	assert(not ui.world.player.health_potion.try_use() and heard.size() == 1)
	ui.player_dice_tray.roll_failed.emit("Prueba de cancelación")
	assert(heard.size() == 1 and Game.has_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(ui.world.player.health_potion.try_use())
	assert(heard == [&"potion", &"potion"])
	helper._deliver(ui.player_dice_tray, [3, 4])
	assert(heard.size() == 2 and not Game.has_object(ObjectCatalog.Objects.HEALTH_POTION))
	assert(ui.world.player.combat.health == 47 and rolls[0] == 2)
	helper._deliver(ui.player_dice_tray, [3, 4])
	assert(heard.size() == 2)
	assert(ui.world.action_sounds.sounds[&"potion"].playing)
	await _dispose(ui)


func test_three_combat_potions_sound_once_each_and_rejections_keep_the_potion() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.combat.begin(MonsterCatalog.get_by_index(1))
	for index: int in [ObjectCatalog.Objects.STRENGTH_POTION, ObjectCatalog.Objects.FURY_POTION, ObjectCatalog.Objects.DRAGON_SCENT_POTION]:
		Game.add_object(index)
	assert(ui.world.player.drink_strength_potion())
	assert(ui.world.player.drink_fury_potion())
	assert(ui.world.player.drink_dragon_scent_potion())
	assert(heard == [&"potion", &"potion", &"potion"])
	Game.add_object(ObjectCatalog.Objects.FURY_POTION)
	assert(not ui.world.player.drink_fury_potion())
	assert(Game.has_object(ObjectCatalog.Objects.FURY_POTION) and heard.size() == 3)
	await _dispose(ui)


func test_map_vines_and_teleport_each_sound_on_commit_without_move_effects() -> void:
	var ui: DungeonUi = _fixture()
	for index: int in [ObjectCatalog.Objects.MAGIC_MAP, ObjectCatalog.Objects.MAGIC_VINE, ObjectCatalog.Objects.TELEPORT_CRYSTAL]:
		Game.add_object(index)
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP * 2]
	target.is_revealed = false
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.selection.use_magic_map())
	assert(heard == [&"magic"])
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.MAGIC_VINE))
	assert(heard == [&"magic", &"magic"])
	ui.world.selection.clear()
	target = ui.world.level.cells[ui.world.player.grid_position + Vector2i.RIGHT * 2]
	assert(ui.world.player.use_teleport_crystal(target))
	assert(not ui.world.action_sounds.footsteps.playing)
	assert(heard == [&"magic", &"magic", &"magic"])
	await _dispose(ui)


func test_ranged_spell_sounds_before_roll_without_equipment_audio_or_result_duplicates() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	ui.player_dice_tray.roll_started.connect(func() -> void: assert(heard == [&"magic"]))
	ui.player_hud._on_object_equipped(ObjectCatalog.Objects.FIRE_BALL, true)
	assert(ui.world.player.ranged_roll_pending and heard == [&"magic"])
	assert(ui.player_hud.equipment_sound.stream == null)
	helper._deliver(ui.player_dice_tray, [1, 2, 3])
	assert(heard == [&"magic"])
	helper._deliver(ui.player_dice_tray, [1, 2, 3])
	assert(heard == [&"magic"])
	await _dispose(ui)


func test_rejected_spell_is_silent_and_cancelled_or_invalid_results_do_not_repeat_cast_audio() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(heard.is_empty())
	var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP * 2)
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	assert(heard == [&"magic"])
	ui.world.ranged_attack.cancel()
	assert(heard == [&"magic"] and Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.FIRE_BALL))
	helper._deliver(ui.player_dice_tray, [0, 2, 3])
	assert(heard == [&"magic", &"magic"] and Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	await _dispose(ui)


func test_sorceress_bolt_sounds_as_magic_but_minotaur_charge_does_not() -> void:
	for archetype: int in [6, 10]:
		var ui: DungeonUi = _fixture()
		Game.character.archetype = archetype
		var target: Cell = helper._monster(ui, ui.world.player.grid_position + Vector2i.UP)
		assert(ui.world.selection.select_cell(target.grid_position))
		if archetype == 6:
			assert(ui.world.ranged_attack.try_sorceress_bolt())
		else:
			assert(ui.world.ranged_attack.try_minotaur_charge())
		helper._deliver(ui.player_dice_tray, [2])
		assert(heard == ([&"magic"] if archetype == 6 else []))
		await _dispose(ui)


func test_ring_sound_occurs_at_pickup_once_not_on_health_bonus_result_or_refresh() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	target.has_ring = true
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(100.0)
	assert(Game.character.has_ring and heard == [&"ring"])
	assert(ui.world.action_sounds.sounds[&"ring"].playing)
	helper._deliver(ui.player_dice_tray, [3])
	ui.world.player.magic_ring._process(0.0)
	Game.events.inventory_changed.emit()
	ui.room_hud._refresh()
	assert(heard == [&"ring"])
	await _dispose(ui)


func test_chest_rejections_and_failed_results_play_error_without_move_sound() -> void:
	var ui: DungeonUi = _fixture()
	var logger: Log = ui.get_node("Log") as Log
	assert(not ui.world.player.can_open_chest() and not logger.error_sound.playing)
	assert(not ui.world.player.open_chest() and logger.error_sound.playing)
	logger.error_sound.stop()
	var cell: Cell = ui.world.player.current_cell
	cell.room_content = RoomCatalog.RoomContent.TREASSURE
	cell.room_inventory = [ObjectCatalog.Objects.STAFF, ObjectCatalog.Objects.BOMB, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.FURY_POTION]
	assert(not ui.world.player.open_chest() and logger.error_sound.playing)
	cell.room_inventory.clear()
	logger.error_sound.stop()
	assert(ui.world.player.open_chest())
	ui.player_dice_tray.roll_failed.emit("Prueba de fallo")
	assert(logger.error_sound.playing and not ui.world.player.chest_roll_pending)
	assert(cell.room_content == RoomCatalog.RoomContent.TREASSURE and heard.is_empty())
	logger.error_sound.stop()
	assert(ui.world.player.open_chest())
	helper._deliver(ui.player_dice_tray, [0, 8])
	assert(logger.error_sound.playing and cell.room_inventory.is_empty() and heard.is_empty())
	await _dispose(ui)


func test_disabled_pool_click_explains_full_health_but_remote_inspection_remains_silent() -> void:
	var ui: DungeonUi = _fixture()
	var logger: Log = ui.get_node("Log") as Log
	ui.world.player.current_cell.room_content = RoomCatalog.RoomContent.HEALING_POOL
	ui.world.player.combat.health = int(Game.character.max_health)
	ui.room_hud._refresh()
	assert(ui.room_hud.healing_pool_drink_button.disabled and not logger.error_sound.playing)
	ui.room_hud.healing_pool_drink_button.gui_input.emit(_click_event())
	assert(logger.error_sound.playing and not ui.world.player.current_cell.healing_pool_used)
	logger.error_sound.stop()
	var remote: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
	remote.room_content = RoomCatalog.RoomContent.HEALING_POOL
	assert(ui.world.selection.select_cell(remote.grid_position))
	ui.room_hud.healing_pool_drink_button.gui_input.emit(_click_event())
	ui.room_hud.healing_pool_drink_button.pressed.emit()
	assert(not logger.error_sound.playing and heard.is_empty())
	await _dispose(ui)


func test_discard_window_uses_one_move_sound_and_full_floor_blocks_it_silently() -> void:
	var ui: DungeonUi = _fixture()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	var details: ObjectDetails = ui.player_hud.object_details
	details.show_object(ObjectCatalog.Objects.STING_SWORD)
	assert(heard.is_empty())
	details.discard_button.pressed.emit()
	assert(heard == [&"object_move"] and not details.visible)
	assert(ui.world.player.pick_up_room_object(ObjectCatalog.Objects.STING_SWORD))
	heard.clear()
	ui.world.player.current_cell.room_inventory = [ObjectCatalog.Objects.STAFF, ObjectCatalog.Objects.BOMB, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.FURY_POTION]
	details.show_object(ObjectCatalog.Objects.STING_SWORD)
	assert(details.discard_button.disabled)
	details.discard_button.pressed.emit()
	assert(heard.is_empty() and Game.has_object(ObjectCatalog.Objects.STING_SWORD))
	await _dispose(ui)


func test_protections_sound_before_reroll_and_never_repeat_at_resolution() -> void:
	for index: int in [ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG, ObjectCatalog.Objects.LUCK_PENDAT]:
		var ui: DungeonUi = _fixture()
		Game.add_object(index)
		var player: Player = ui.world.player
		var target: Cell = helper._monster(ui, player.grid_position + Vector2i.UP)
		player._encounter_cell = target
		player.combat.begin(target.monster)
		player.combat.fight_round()
		helper._deliver(ui.player_dice_tray, [1, 5])
		helper._deliver(ui.enemy_dice_tray, [5, 5])
		assert(heard.is_empty())
		var reroll_tray: DiceTray = ui.enemy_dice_tray if index == ObjectCatalog.Objects.WITCH_DICE else ui.player_dice_tray
		reroll_tray.roll_started.connect(func() -> void: assert(heard == [&"magic"]))
		ui.damage_choice.choose(index)
		await get_tree().create_timer(0.04).timeout
		assert(heard == [&"magic"])
		if index != ObjectCatalog.Objects.DRAGON_SONG:
			if index == ObjectCatalog.Objects.WITCH_DICE:
				ui.combat_dice_sequence.witch.accept() # Held/double clicks cannot replay the effect.
			else:
				ui.luck_pendant.accept()
			var replacement: Array[int] = [1, 1]
			if index == ObjectCatalog.Objects.LUCK_PENDAT:
				replacement[0] = 6
				replacement[1] = 5
			helper._deliver(reroll_tray, replacement)
			await get_tree().create_timer(0.04).timeout
		assert(heard == [&"magic"])
		assert(Game.has_object(index) == (index == ObjectCatalog.Objects.LUCK_PENDAT))
		ui.damage_choice.choose(index)
		assert(heard == [&"magic"])
		await _dispose(ui)


func test_pit_only_final_one_or_two_play_fall_once_and_audio_survives_retreat_pause() -> void:
	for face: int in range(1, 7):
		var ui: DungeonUi = _fixture()
		var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
		target.room_content = RoomCatalog.RoomContent.PIT
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(100.0)
		assert(heard.is_empty())
		helper._deliver(ui.player_dice_tray, [face])
		if face <= 2:
			assert(heard == [&"fall"] and get_tree().paused)
			await get_tree().process_frame
			assert(ui.world.action_sounds.sounds[&"fall"].playing)
			assert(ui.world.action_sounds.sounds[&"fall"].process_mode == Node.PROCESS_MODE_ALWAYS)
		else:
			assert(heard.is_empty() and not get_tree().paused)
		helper._deliver(ui.player_dice_tray, [1])
		assert(heard.size() == (1 if face <= 2 else 0))
		await _dispose(ui)


func test_fairy_and_cancelled_pit_do_not_play_falling() -> void:
	for fairy: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		if fairy:
			Game.character.archetype = 9
		var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
		target.room_content = RoomCatalog.RoomContent.PIT
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(100.0)
		if not fairy:
			ui.world.player.cancel_trap_roll(true)
		helper._deliver(ui.player_dice_tray, [1])
		assert(heard.is_empty() and not get_tree().paused)
		await _dispose(ui)


func test_pendant_delays_fall_until_final_result_and_can_prevent_it() -> void:
	for final_face: int in [2, 6]:
		var ui: DungeonUi = _fixture()
		Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT)
		var target: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
		target.room_content = RoomCatalog.RoomContent.PIT
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(100.0)
		helper._deliver(ui.player_dice_tray, [1])
		assert(ui.luck_pendant.pending and heard.is_empty())
		ui.luck_pendant.accept()
		await get_tree().create_timer(0.04).timeout
		assert(heard == [&"magic"])
		helper._deliver(ui.player_dice_tray, [final_face])
		await get_tree().create_timer(0.04).timeout
		assert(heard.size() == (2 if final_face <= 2 else 1))
		if final_face <= 2:
			assert(heard.back() == &"fall" and get_tree().paused)
		else:
			assert(not get_tree().paused)
		await _dispose(ui)


func test_local_rockfall_plays_on_collapse_not_again_on_retreat_or_damage() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player._visited_cells.clear()
	player._visited_cells.append(player.current_cell)
	var target: Cell = ui.world.level.cells[player.grid_position + Vector2i.UP]
	target.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(100.0)
	assert(player.open_chest() and heard.is_empty())
	helper._deliver(ui.player_dice_tray, [1, 1])
	assert(target.is_rockfall and heard == [&"rocks"])
	assert(ui.world.action_sounds.sounds[&"rocks"].playing)
	player._on_chest_result([1, 1])
	player._process(100.0)
	await get_tree().create_timer(0.04).timeout
	helper._deliver(ui.player_dice_tray, [3])
	assert(heard == [&"rocks"] and player.combat.health == 37)
	await _dispose(ui)


func test_remote_rockfall_plays_once_without_player_fall_or_damage() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var target: Cell = ui.world.level.cells[player.grid_position + Vector2i.UP * 2]
	target.treasures_remaining = 1
	assert(player.open_ranged_treasures(target))
	await get_tree().create_timer(0.04).timeout
	helper._deliver(ui.player_dice_tray, [1, 1])
	assert(heard == [&"rocks"] and target.is_rockfall)
	assert(player.combat.health == 40 and not player.trap_roll_pending and not player.is_moving)
	helper._deliver(ui.player_dice_tray, [1, 1])
	assert(heard == [&"rocks"])
	await _dispose(ui)


func test_disabled_local_chest_click_is_rejected_without_opening_it() -> void:
	var ui: DungeonUi = _fixture()
	ui.world.player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	ui.world.player.is_building = true
	ui.room_hud._refresh()
	assert(ui.room_hud.chest_open_button.disabled)
	ui.room_hud.chest_open_button.gui_input.emit(_click_event())
	assert((ui.get_node("Log") as Log).error_sound.playing)
	assert(not ui.world.player.chest_roll_pending and heard.is_empty())
	await _dispose(ui)
