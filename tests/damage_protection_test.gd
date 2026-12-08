class_name DamageProtectionTest
extends Node

const HELPERS = preload("res://tests/ranged_attack_test.gd")
const SONG = ObjectCatalog.Objects.DRAGON_SONG
const PENDANT = ObjectCatalog.Objects.LUCK_PENDAT
const WITCH = ObjectCatalog.Objects.WITCH_DICE
var _helper: RangedAttackTest


func _fixture(items: Array[int] = [PENDANT, WITCH, SONG]) -> DungeonUi:
	_helper = HELPERS.new() as RangedAttackTest
	add_child(_helper)
	var ui: DungeonUi = _helper._fixture()
	for index: int in items:
		assert(Game.add_object(index))
	return ui


func _begin(ui: DungeonUi, dragon: bool = false) -> void:
	var player: Player = ui.world.player
	var cell: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	cell.monster = MonsterCatalog.get_by_index(0 if dragon else 1)
	player._encounter_cell = cell
	player.combat.begin(cell.monster)
	player.combat.fight_round()


func _round(ui: DungeonUi, blue: Array[int], red: Array[int]) -> void:
	_helper._deliver(ui.player_dice_tray, blue)
	_helper._deliver(ui.enemy_dice_tray, red)


func _choose(ui: DungeonUi, index: int) -> void:
	ui.damage_choice.choose(index)
	await get_tree().create_timer(0.04).timeout


func test_one_hbox_owned_usable_cards_and_song_can_be_chosen_first() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	_round(ui, [1, 5], [5, 5])
	assert(ui.damage_choice.items.get_child_count() == 3)
	assert(ui.damage_choice.options == [PENDANT, WITCH, SONG])
	assert(not ui.luck_pendant.pending and not ui.combat_dice_sequence.witch.pending)
	assert(not Game.can_change_equipment() and not ui.world.player.move_to_adjacent(Vector2i.UP))
	var equipment: Dictionary = Game.character.equipment.duplicate()
	var card: ObjectCard = ui.damage_choice.cards[SONG]
	card._on_hold_started()
	card._on_activation_button_pressed()
	ui.damage_choice.choose(SONG) # Double clicks cannot consume/resolve twice.
	await get_tree().create_timer(0.04).timeout
	var combat: CombatEncounter = ui.world.player.combat
	assert(combat.round_number == 1 and combat.health == 99 and combat.enemy_health == 12)
	assert(combat.last_round.player_dice == [1, 5] and combat.last_round.monster_dice == [5, 5])
	assert(combat.last_round.player_total == 6 and combat.last_round.monster_total == 12)
	assert(combat.last_round.damage_to_player == 0 and combat.last_round.prevented_damage == 6)
	assert(SONG not in Game.character.inventory and PENDANT in Game.character.inventory and WITCH in Game.character.inventory)
	assert(not combat.luck_used and Game.character.equipment == equipment)
	assert(not ui.damage_choice.pending and not ui.combat_dice_sequence.busy)
	await _dispose(ui)


func test_only_owned_cards_are_shown_and_song_does_not_protect_the_next_round() -> void:
	var ui: DungeonUi = _fixture([SONG])
	_begin(ui)
	_round(ui, [1, 1], [6, 6])
	assert(ui.damage_choice.options == [SONG])
	assert(not (ui.damage_choice.cards[PENDANT] as ObjectCard).visible)
	assert(not (ui.damage_choice.cards[WITCH] as ObjectCard).visible)
	await _choose(ui, SONG)
	ui.world.player.combat.fight_round()
	_round(ui, [1, 1], [6, 6])
	assert(ui.world.player.combat.health == 89 and ui.world.player.combat.round_number == 2)
	assert(ui.world.player.combat.last_round.prevented_damage == 0 and not ui.damage_choice.visible)
	await _dispose(ui)


func test_both_reroll_orders_recalculate_damage_and_leave_only_song() -> void:
	for witch_first: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		_begin(ui)
		_round(ui, [1, 5], [6, 6])
		assert(ui.damage_choice.dialog_text.contains("Perderás 8 de vida"))
		await _choose(ui, WITCH if witch_first else PENDANT)
		var first_result: Array[int] = [5, 5]
		if not witch_first:
			first_result = [6, 5]
		_helper._deliver(ui.enemy_dice_tray if witch_first else ui.player_dice_tray, first_result)
		await get_tree().create_timer(0.04).timeout
		assert(ui.damage_choice.dialog_text.contains("Perderás %d de vida" % (6 if witch_first else 3)))
		assert(ui.damage_choice.options == ([PENDANT, SONG] if witch_first else [WITCH, SONG]))
		await _choose(ui, PENDANT if witch_first else WITCH)
		var second_result: Array[int] = [6, 5]
		if not witch_first:
			second_result = [5, 5]
		_helper._deliver(ui.player_dice_tray if witch_first else ui.enemy_dice_tray, second_result)
		await get_tree().create_timer(0.04).timeout
		assert(ui.damage_choice.options == [SONG])
		assert(ui.damage_choice.dialog_text.contains("Perderás 1 de vida"))
		assert(ui.world.player.combat.round_number == 0 and ui.world.player.combat.health == 99)
		await _choose(ui, SONG)
		assert(ui.world.player.combat.last_round.player_dice == [6, 5])
		assert(ui.world.player.combat.last_round.monster_dice == [5, 5])
		assert(ui.world.player.combat.last_round.prevented_damage == 1)
		assert(ui.world.player.combat.luck_used and PENDANT in Game.character.inventory)
		assert(WITCH not in Game.character.inventory and SONG not in Game.character.inventory)
		await _dispose(ui)


func test_successful_reroll_ends_choice_without_spending_song() -> void:
	for witch: bool in [false, true]:
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var blue: Array[int] = [1, 6]
		var red: Array[int] = [3, 3]
		var replacement: Array[int] = [6, 6]
		if witch:
			blue = [5, 6]
			red = [6, 6]
			replacement = [1, 1]
		_round(ui, blue, red)
		await _choose(ui, WITCH if witch else PENDANT)
		_helper._deliver(ui.enemy_dice_tray if witch else ui.player_dice_tray, replacement)
		await get_tree().create_timer(0.04).timeout
		assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 1)
		assert(not ui.damage_choice.pending and SONG in Game.character.inventory)
		await _dispose(ui)


func test_no_panel_when_winning_tied_or_armor_prevents_damage() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		var blue: Array[int] = [2, 4]
		var red: Array[int] = [2, 2]
		if mode == 2:
			Game.character.armor = 30
			blue = [1, 1]
			red = [6, 6]
		elif mode == 0:
			blue = [6, 6]
			red = [1, 1]
		_round(ui, blue, red)
		assert(not ui.damage_choice.pending and ui.world.player.combat.round_number == 1)
		assert(SONG in Game.character.inventory and ui.world.player.combat.health == 99)
		await _dispose(ui)


func test_song_blocks_the_real_four_dice_dragon_without_altering_totals() -> void:
	var ui: DungeonUi = _fixture([SONG])
	_begin(ui, true)
	_round(ui, [1, 1], [6, 6, 6, 6])
	await _choose(ui, SONG)
	assert(ui.world.player.combat.last_round.monster_total == 24)
	assert(ui.world.player.combat.last_round.prevented_damage == 20)
	assert(ui.world.player.combat.health == 99 and ui.world.player.combat.enemy_health == 20)
	assert(ui.world.player.combat.active and ui.world.player.combat.round_number == 1)
	await _dispose(ui)


func test_cancel_pause_and_stale_choice_do_not_consume_song_or_apply_damage() -> void:
	for mode: int in range(3):
		var ui: DungeonUi = _fixture()
		_begin(ui)
		_round(ui, [1, 1], [6, 6])
		var generation: int = ui.combat_dice_sequence._generation
		if mode == 1:
			ui.damage_choice.choose(SONG)
		elif mode == 2:
			get_tree().paused = true
			ui.damage_choice.choose(SONG)
			get_tree().paused = false
		ui.combat_dice_sequence.cancel()
		await get_tree().create_timer(0.04).timeout
		ui.combat_dice_sequence._on_protection_selected(SONG, generation)
		assert(SONG in Game.character.inventory and ui.world.player.combat.health == 99)
		assert(ui.world.player.combat.round_number == 0 and not ui.damage_choice.pending)
		assert(not ui.combat_dice_sequence.busy and not ui.world.player.combat.round_pending)
		await _dispose(ui)


func test_environment_shows_only_pendant_and_never_spends_song_or_witch() -> void:
	for content: RoomCatalog.RoomContent in [RoomCatalog.RoomContent.SPEAR_TRAP, RoomCatalog.RoomContent.VINES, RoomCatalog.RoomContent.PIT]:
		var ui: DungeonUi = _fixture()
		var cell: Cell = ui.world.level.cells[ui.world.player.grid_position + Vector2i.UP]
		cell.room_content = content
		assert(ui.world.player.move_to_adjacent(Vector2i.UP))
		ui.world.player._process(10.0)
		_helper._deliver(ui.player_dice_tray, [1])
		assert(ui.damage_choice.options == [PENDANT])
		assert(ui.luck_pendant.pending and not ui.combat_dice_sequence.witch.pending)
		await _choose(ui, PENDANT)
		_helper._deliver(ui.player_dice_tray, [6])
		await get_tree().create_timer(0.04).timeout
		assert(not ui.world.player.is_dead and not ui.world.player.trap_roll_pending)
		assert(SONG in Game.character.inventory and WITCH in Game.character.inventory)
		await _dispose(ui)


func test_receiving_lethal_damage_rescues_but_song_preserves_sandals_and_armor() -> void:
	for use_song: bool in [false, true]:
		var ui: DungeonUi = _fixture([SONG])
		var player: Player = ui.world.player
		player._start_cell = player.current_cell
		player._visited_cells.assign([player.current_cell])
		assert(Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		assert(Game.equip_object(ObjectCatalog.Objects.MAGIC_SANDALS))
		assert(Game.add_object(ObjectCatalog.Objects.RUSTY_ARMOR))
		assert(Game.equip_object(ObjectCatalog.Objects.RUSTY_ARMOR))
		player.combat.health = 1
		_begin(ui)
		_round(ui, [1, 1], [6, 6])
		await _choose(ui, SONG if use_song else -1)
		assert(player.combat.health == 1 and not player.is_dead)
		assert(player.combat.active == use_song)
		assert((SONG in Game.character.inventory) == not use_song)
		assert((ObjectCatalog.Objects.MAGIC_SANDALS in Game.character.inventory) == use_song)
		assert((ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory) == use_song)
		assert(not ui.damage_choice.pending and not ui.level_actions.defeat.visible)
		await _dispose(ui)


func test_inspection_does_not_use_or_drop_item_and_escape_does_not_use_song() -> void:
	var ui: DungeonUi = _fixture([SONG])
	_begin(ui)
	_round(ui, [1, 1], [6, 6])
	var card: ObjectCard = ui.damage_choice.cards[SONG]
	card._on_hold_started()
	card._on_hold_timeout()
	assert(ui.damage_choice.details.visible and ui.damage_choice.details.discard_button.disabled)
	ui.damage_choice.choose(SONG)
	assert(SONG in Game.character.inventory and ui.world.player.combat.round_number == 0)
	ui.damage_choice.details.close_details()
	await _choose(ui, -1)
	ui.world.player.combat.escape()
	assert(ui.world.player.combat.health == 88 and SONG in Game.character.inventory)
	await _dispose(ui)


func test_invalid_initial_dice_cancel_without_offering_or_spending_song() -> void:
	for mode: int in range(4):
		var ui: DungeonUi = _fixture([SONG])
		_begin(ui)
		var invalid: Array[int] = [0, 6]
		if mode % 2 == 1:
			invalid = [3]
		if mode < 2:
			_helper._deliver(ui.player_dice_tray, invalid)
		else:
			_helper._deliver(ui.player_dice_tray, [1, 1])
			_helper._deliver(ui.enemy_dice_tray, invalid)
		assert(SONG in Game.character.inventory and not ui.damage_choice.pending)
		assert(ui.world.player.combat.health == 99 and ui.world.player.combat.round_number == 0)
		assert(not ui.world.player.combat.round_pending and not ui.combat_dice_sequence.busy)
		await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()
	_helper = null
