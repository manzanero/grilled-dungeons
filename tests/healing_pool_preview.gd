class_name HealingPoolPreview
extends StingSwordPreview

func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de poza"
	Game.character.max_health = 14
	Game.character.health = 8
	Game.character.has_ring = true
	Game.character.ring_health_bonus = 4
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.IRON_AXE)
	world.player.current_cell.room_content = RoomCatalog.RoomContent.GAS_HAZARD
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = null
	target.room_content = RoomCatalog.RoomContent.HEALING_POOL
	target.room_roll = 12
	world.level.metadata.rooms[12]["count"] = 1
	world.level.metadata.rooms[12]["used"] = 1
	world.level.metadata.rooms[12]["consumed"] = 0
	_on_update_rooms(world.level.metadata.rooms)
	room_hud.healing_pool_drink_button.name = "DrinkFromPoolButton"
	world.player.healing_pool_drunk.connect(_trace_pool)
	world.player.cell_changed.connect(_trace_cell)
	player_dice_tray.roll_started.connect(_unexpected_roll)
	Game.events.stats_changed.connect(_trace_stats)
	room_hud._refresh()


func _trace_pool(cell: Cell) -> void:
	print("LIVE_POOL_DRINK hp=", Game.character.health, "/", Game.character.max_health, " spent=", cell.healing_pool_used, " consumed=", world.level.metadata.rooms[12].consumed, " ring_bonus=", Game.character.ring_health_bonus)


func _trace_cell(cell: Cell) -> void:
	print("LIVE_POOL_CELL position=", cell.grid_position, " hp=", Game.character.health, "/", Game.character.max_health, " content=", cell.room_content, " spent=", cell.healing_pool_used)


func _trace_stats() -> void:
	print("LIVE_POOL_STATS hp=", Game.character.health, "/", Game.character.max_health)


func _unexpected_roll() -> void:
	print("LIVE_POOL_UNEXPECTED_DICE")
