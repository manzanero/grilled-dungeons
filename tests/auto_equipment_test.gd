class_name AutoEquipmentTest
extends Node

const HELPER = preload("res://tests/ranged_attack_test.gd")


func _pick_up(player: Player, item: int) -> bool:
	player.current_cell.room_inventory.append(item)
	return player.pick_up_room_object(item)


func test_pickups_fill_free_slots_but_do_not_replace_equipment() -> void:
	var helper: RangedAttackTest = HELPER.new()
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	var player: Player = ui.world.player
	assert(_pick_up(player, ObjectCatalog.Objects.IRON_AXE))
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.IRON_AXE and Game.character.bonus == 2)
	assert(_pick_up(player, ObjectCatalog.Objects.STAFF))
	assert(ObjectCatalog.Objects.STAFF not in Game.character.equipment.values())
	assert(not Game.character.equipment.has("hand_2"))
	assert(_pick_up(player, ObjectCatalog.Objects.STING_SWORD))
	assert(Game.character.equipment.hand_2 == ObjectCatalog.Objects.STING_SWORD and Game.character.bonus == 3)
	assert(_pick_up(player, ObjectCatalog.Objects.MACE))
	assert(ObjectCatalog.Objects.MACE not in Game.character.equipment.values())
	assert(_pick_up(player, ObjectCatalog.Objects.RUSTY_ARMOR))
	assert(_pick_up(player, ObjectCatalog.Objects.STEEL_ARMOR))
	assert(Game.character.equipment.armor == ObjectCatalog.Objects.RUSTY_ARMOR and Game.has_object(ObjectCatalog.Objects.RUSTY_ARMOR))
	assert(_pick_up(player, ObjectCatalog.Objects.MAGIC_SANDALS))
	assert(Game.character.equipment.shoes == ObjectCatalog.Objects.MAGIC_SANDALS)
	assert(not _pick_up(player, ObjectCatalog.Objects.TALKING_BOOTS))
	assert(ObjectCatalog.Objects.TALKING_BOOTS in player.current_cell.room_inventory)
	await helper._dispose(ui)
	helper.free()


func test_two_handed_pickup_equip_does_not_consume_or_fire_other_pickups() -> void:
	var helper: RangedAttackTest = HELPER.new()
	add_child(helper)
	var ui: DungeonUi = helper._fixture()
	var player: Player = ui.world.player
	assert(Game.remove_object(ObjectCatalog.Objects.BOW))
	assert(_pick_up(player, ObjectCatalog.Objects.BOW))
	assert(_pick_up(player, ObjectCatalog.Objects.HEALTH_POTION))
	assert(_pick_up(player, ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(Game.character.equipment.is_empty() and not ui.player_dice_tray.busy)
	assert(Game.has_object(ObjectCatalog.Objects.HEALTH_POTION) and Game.has_object(ObjectCatalog.Objects.DRAGON_SPEAR))
	assert(_pick_up(player, ObjectCatalog.Objects.STAFF))
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.STAFF and Game.character.equipment.hand_2 == ObjectCatalog.Objects.STAFF)
	assert(_pick_up(player, ObjectCatalog.Objects.STING_SWORD))
	assert(Game.character.equipment.hand_1 == ObjectCatalog.Objects.STAFF and Game.character.equipment.hand_2 == ObjectCatalog.Objects.STAFF)
	assert(not _pick_up(player, ObjectCatalog.Objects.STING_SWORD))
	assert(Game.character.inventory.count(ObjectCatalog.Objects.STING_SWORD) == 1)
	assert(not ui.player_dice_tray.busy)
	await helper._dispose(ui)
	helper.free()
