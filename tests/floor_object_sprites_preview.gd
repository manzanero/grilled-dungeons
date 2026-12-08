class_name FloorObjectSpritesPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Objetos en el suelo", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	world.player.current_cell.initialize(4, 0, true)
	world.player.current_cell.is_exit = false
	world.player.current_cell.has_ring = false
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.events.inventory_changed.emit()
	for index: int in [ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.IRON_AXE]:
		Game.add_object(index)
		world.player.drop_object(index)
	for slot: int in range(room_hud._room_cards.size()):
		room_hud._room_cards[slot].activation_button.name = "PickFloor%dButton" % slot
	world.player.room_inventory_changed.connect(_trace_floor)
	_trace_floor(world.player.current_cell)


func _trace_floor(cell: Cell) -> void:
	var visible_slots: Array[int] = []
	for slot: int in range(cell.floor_item_sprites.size()):
		var sprite: Sprite3D = cell.floor_item_sprites[slot]
		if sprite.visible:
			visible_slots.append(slot)
	print("LIVE_FLOOR_OBJECTS ground=", cell.room_inventory, " visible_slots=", visible_slots, " inventory=", Game.character.inventory)
