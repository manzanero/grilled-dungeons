class_name EngineerRerollAbilityPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Ingeniera de prueba", 3, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	var origin: Cell = world.player.current_cell
	origin.is_exit = false
	origin.has_ring = false
	origin.monster = null
	origin.initialize(4, 0, true)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.is_exit = false
	target.has_ring = false
	target.monster = null
	target.initialize(4, 0, false)
	var east: Cell = world.level.cells[world.player.grid_position + Vector2i.RIGHT]
	east.is_exit = false
	east.has_ring = false
	east.monster = null
	east.initialize(4, 0, false)
	# Start at a known preview; the requested replacement uses real physical dice.
	for entry: Dictionary in world.level.metadata.rooms.values():
		entry["count"] = 0
		entry["content"] = RoomCatalog.RoomContent.EMPTY
		entry["index"] = 4
	world.construction.direction = Vector2i.UP
	world.construction.target = target
	world.construction.room_roll = 6
	world.construction._show_preview()
	player_hud.character_button.name = "EngineerRerollButton"
	player_dice_tray.hold_seconds = 0.15
	player_dice_tray.roll_timeout = 4.0
	Game.events.log_added.connect(_trace_log)
	player_dice_tray.result_ready.connect(_trace_result)
	world.construction.cell_built.connect(_trace_built)
	room_hud._refresh()
	print("LIVE_ENGINEER_READY preview_room=6 used=", world.construction.engineer_reroll_used_for(target))


func _trace_result(values: Array[int]) -> void:
	print("LIVE_ENGINEER_PHYSICAL faces=", values, " second_room=", world.construction.room_roll, " preview=", is_instance_valid(world.construction.preview), " used=", world.construction.engineer_reroll_used_for(world.construction.target))


func _trace_log(level: int, message: String) -> void:
	if level == Log.Level.WARNING:
		print("LIVE_ENGINEER_REJECT ", message)


func _trace_built(cell: Cell) -> void:
	print("LIVE_ENGINEER_BUILT cell=", cell.grid_position, " second_room=", cell.room_roll, " revealed=", cell.is_revealed, " used=", world.construction.engineer_reroll_used_for(cell))
