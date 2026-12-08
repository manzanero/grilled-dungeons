class_name DungeonAbandonmentPreview
extends DungeonUi


func _enter_tree() -> void:
	if bool(Game.character.get("_abandonment_preview", false)):
		return
	Game.create_character("Prueba de retirada", 5, 1)
	Game.dungeon_id = 1
	Game.character["_abandonment_preview"] = true
	Game.character.health = 7
	Game.character.inventory.assign([ObjectCatalog.Objects.IRON_AXE, ObjectCatalog.Objects.MAGIC_SWORD, ObjectCatalog.Objects.MAGIC_SHIELD, ObjectCatalog.Objects.HEALTH_POTION, ObjectCatalog.Objects.MAGIC_SANDALS, ObjectCatalog.Objects.BOW])
	Game.character.equipment = {"hand_1": ObjectCatalog.Objects.MAGIC_SWORD}
	Game.refresh_stats()


func _ready() -> void:
	super._ready()
	var abandonment: DungeonAbandonment = level_actions.abandonment
	abandonment.tray.roll_timeout = 2.5
	abandonment.tray.hold_seconds = 0.2
	abandonment.tray.dice_settled.connect(_on_settled)
	abandonment.tray.result_ready.connect(_on_result)
	abandonment.continued.connect(_on_continue)
	player_hud.object_details.visibility_changed.connect(_trace_inspection)
	Game.events.log_added.connect(_trace_equipment)
	print("LIVE_ABANDONMENT_BOOT health=", Game.character.health, "/", Game.character.max_health, " inventory=", Game.character.inventory, " dungeon=", Game.dungeon_id, " at_entrance=", world.player.current_cell.grid_position == world.level.start_position, " paused=", get_tree().paused)


func _on_settled(values: Array[int]) -> void:
	print("LIVE_ABANDONMENT_PHYSICAL faces=", values, " recovery=", level_actions.abandonment.tray.used_recovery)


func _on_result(values: Array[int]) -> void:
	var abandonment: DungeonAbandonment = level_actions.abandonment
	print("LIVE_ABANDONMENT_LOSSES die=", values, " lost=", abandonment.lost_objects, " survivors=", Game.character.inventory, " health_before_continue=", Game.character.health, " paused=", get_tree().paused)


func _on_continue() -> void:
	print("LIVE_ABANDONMENT_CONTINUE survivors=", Game.character.inventory)


func _trace_inspection() -> void:
	print("LIVE_INSPECTION visible=", player_hud.object_details.visible, " equipped=", Game.character.equipment, " ms=", Time.get_ticks_msec())


func _trace_equipment(_level: int, message: String) -> void:
	if message.contains("Equipas"):
		print("LIVE_EQUIPMENT ", message, " ms=", Time.get_ticks_msec())
