class_name PitPreview
extends DungeonUi


func _enter_tree() -> void:
	if bool(Game.character.get("_pit_preview", false)):
		return
	Game.create_character("Prueba de foso", 5, 1)
	Game.dungeon_id = 1
	Game.character["_pit_preview"] = true
	Game.character.health = 17
	Game.character.max_health = 150
	Game.character.inventory.assign([ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.MAGIC_ARMOR, ObjectCatalog.Objects.BOW])


func _ready() -> void:
	super._ready()
	for step: int in range(2):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var pit: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	pit.room_content = RoomCatalog.RoomContent.PIT
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	player_dice_tray.roll_started.connect(_on_started)
	player_dice_tray.result_ready.connect(_on_result)
	level_actions.abandonment.tray.roll_timeout = 1.5
	level_actions.abandonment.tray.hold_seconds = 0.15
	level_actions.abandonment.tray.result_ready.connect(_on_losses)
	room_hud._refresh()
	print("LIVE_PIT_BOOT health=", Game.character.health, " inventory=", Game.character.inventory, " entrance=", world.player.grid_position == world.level.start_position, " paused=", get_tree().paused)


func _on_losses(values: Array[int]) -> void:
	print("LIVE_PIT_LOSSES physical_faces=", values, " lost=", level_actions.abandonment.lost_objects, " survivors=", Game.character.inventory, " health=", Game.character.health, " forced=", level_actions.abandonment.forced_by_pit)


func _on_started() -> void:
	print("PIT_ROLL_STARTED health=", world.player.combat.health, " pending=", world.player.trap_roll_pending, " count=", player_dice_tray._count)


func _on_result(values: Array[int]) -> void:
	print("PIT_RESULT physical_faces=", values, " health=", world.player.combat.health, " dead=", world.player.is_dead, " pending=", world.player.trap_roll_pending, " message=", world.player.environment_message)
