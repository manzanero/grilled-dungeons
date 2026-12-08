class_name DragonSpearOpeningTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")
var helper: RangedAttackTest


func _fixture() -> DungeonUi:
	helper = HELPER.new() as RangedAttackTest
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	Game.character.has_ring = true
	Game.add_object(ObjectCatalog.Objects.DRAGON_SPEAR)
	return ui


func _exit(ui: DungeonUi, distance: int = 1) -> Cell:
	var cell: Cell = ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.UP * distance]
	cell.monster = null
	cell.is_exit = true
	cell.dragon_cleared = false
	return cell


func _begin(ui: DungeonUi, target: Cell) -> void:
	assert(ui.world.selection.select_cell(target.grid_position))
	assert(ui.world.player.is_at_room_center() and not ui.world.player.combat.active)


func _dispose(ui: DungeonUi) -> void:
	await helper._dispose(ui)
	helper.free()


func test_active_dragon_combat_rejects_spear_without_consumption_or_dice() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _exit(ui)
	assert(ui.world.player.move_to_adjacent(Vector2i.UP))
	ui.world.player._process(100.0)
	assert(ui.world.player.combat.active)
	var health_before: int = target.get_encounter_health()
	assert(not ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(Game.has_object(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(target.get_encounter_health() == health_before and not ui.player_dice_tray.busy)
	await _dispose(ui)


func test_exit_dragon_reference_is_stable_local_and_reset_on_initialize() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _exit(ui)
	var dragon: MonsterCatalog.MonsterDefinition = target.get_encounter()
	assert(target.get_encounter() == dragon)
	assert(target.get_encounter_health() == dragon.max_health)
	var other: Cell = ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.RIGHT]
	other.is_exit = true
	other.dragon_cleared = false
	assert(other.get_encounter() != dragon)
	target.monster_health = 5
	assert(target.get_encounter() == dragon and dragon.max_health == MonsterCatalog.get_by_index(0).max_health)
	target.initialize(4, 0, true)
	assert(target.get_encounter() != dragon)
	target.clear_encounter()
	assert(target.get_encounter() == null)
	await _dispose(ui)


func test_hud_spear_from_center_hits_unmoved_exit_dragon_and_consumes_once() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _exit(ui)
	_begin(ui, target)
	var dragon: MonsterCatalog.MonsterDefinition = target.get_encounter()
	var health_before: int = target.get_encounter_health()
	assert(ui.world.ranged_attack.can_use(ObjectCatalog.Objects.DRAGON_SPEAR, target))
	ui.player_hud._inventory_cards[1]._on_hold_started()
	ui.player_hud._inventory_cards[1]._on_activation_button_pressed()
	assert(ui.world.player.ranged_roll_pending and ui.player_dice_tray._count == 3)
	helper._deliver(ui.player_dice_tray, [1, 2, 3])
	assert(target.monster_health == health_before - 6 and target.get_encounter() == dragon)
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	assert(not target.dragon_cleared and not ui.world.ranged_attack.traversal.busy)
	helper._deliver(ui.player_dice_tray, [1, 2, 3])
	assert(target.get_encounter_health() == health_before - 6)
	ui.world.player._process(100.0)
	ui.world.ranged_attack._process(0.0)
	assert(ui.world.player.combat.enemy == dragon and ui.world.player.combat.enemy_health == health_before - 6)
	assert(ui.world.player.combat.opening_shot_used and ui.world.player.combat.round_number == 0)
	assert(ui.world.player.combat.round_pending and ui.player_dice_tray._count == 2)
	await _dispose(ui)


func test_failed_cancelled_and_invalid_spear_openers_preserve_item_and_allow_retry() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _exit(ui)
	_begin(ui, target)
	var health_before: int = target.get_encounter_health()
	for failure: int in range(3):
		assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
		match failure:
			0: ui.player_dice_tray.cancel_roll()
			1: ui.player_dice_tray.roll_failed.emit("Interrupción de prueba")
			2: helper._deliver(ui.player_dice_tray, [6, 6])
		assert(ObjectCatalog.Objects.DRAGON_SPEAR in Game.character.inventory)
		assert(target.get_encounter_health() == health_before)
		assert(not ui.world.player.combat.opening_shot_used and not ui.world.player.combat.opening_shot_pending)
		helper._deliver(ui.player_dice_tray, [6, 6, 6])
		assert(target.get_encounter_health() == health_before)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	helper._deliver(ui.player_dice_tray, [1, 1, 1])
	assert(target.get_encounter_health() == health_before - 3)
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	await _dispose(ui)


func test_relocated_dragon_keeps_identity_and_accepts_spear_as_new_encounter_opener() -> void:
	var ui: DungeonUi = _fixture()
	var origin: Cell = _exit(ui, 2)
	var landing: Cell = ui.world.level.cells[RangedAttackTest.ORIGIN + Vector2i.UP]
	var dragon: MonsterCatalog.MonsterDefinition = origin.get_encounter()
	ui.world.ranged_attack._relocate(origin, landing, dragon)
	assert(origin.get_encounter() == null and landing.get_encounter() == dragon)
	assert(origin.dragon_location == landing and landing.dragon_origin == origin)
	_begin(ui, landing)
	var health_before: int = landing.get_encounter_health()
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	helper._deliver(ui.player_dice_tray, [1, 2, 3])
	assert(landing.get_encounter_health() == health_before - 6)
	assert(not origin.dragon_cleared and origin.dragon_location == landing)
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	await _dispose(ui)


func test_spear_kill_clears_unmoved_exit_without_starting_normal_round() -> void:
	var ui: DungeonUi = _fixture()
	var target: Cell = _exit(ui)
	target.monster_health = 1
	_begin(ui, target)
	assert(ui.world.ranged_attack.try_use(ObjectCatalog.Objects.DRAGON_SPEAR))
	helper._deliver(ui.player_dice_tray, [6, 6, 6])
	assert(target.dragon_cleared and target.get_encounter() == null)
	assert(not ui.world.player.is_completed and not ui.world.player.combat.active)
	assert(ui.world.player.combat.round_number == 0 and not ui.world.player.combat.round_pending)
	assert(not ui.world.player.ranged_equipment_locked)
	assert(ObjectCatalog.Objects.DRAGON_SPEAR not in Game.character.inventory)
	await _dispose(ui)
