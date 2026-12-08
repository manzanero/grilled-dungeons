class_name FairyAbilityPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Hada de prueba", 9, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	for step: int in range(3):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	world.level.cells[world.player.grid_position + Vector2i.UP].room_content = RoomCatalog.RoomContent.FIRE_TRAP
	world.level.cells[world.player.grid_position + Vector2i.UP * 2].room_content = RoomCatalog.RoomContent.PIT
	world.player.cell_changed.connect(_on_arrival)
	room_hud._refresh()
	print("LIVE_FAIRY_BOOT health=", Game.character.health, " position=", world.player.grid_position)


func _on_arrival(_cell: Cell) -> void:
	_trace_arrival.call_deferred()


func _trace_arrival() -> void:
	print("LIVE_FAIRY_ARRIVAL content=", world.player.current_cell.room_content, " health=", Game.character.health, " trap_pending=", world.player.trap_roll_pending, " dice_busy=", player_dice_tray.busy, " forced_retreat=", level_actions.abandonment.forced_by_pit, " message=", world.player.environment_message)
