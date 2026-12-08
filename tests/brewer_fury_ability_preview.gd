class_name BrewerFuryAbilityPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Cervecero de prueba", 2, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	for step: int in range(2):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.get_by_index(6)
	target.room_content = RoomCatalog.RoomContent.MONSTER
	target.monster_roll = 7
	world.level.metadata.monsters[7].used = 1
	world.level.metadata.monsters[7].killed = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.events.inventory_changed.emit()
	Game.events.stats_changed.emit()
	player_hud.character_button.name = "BrewerFuryButton"
	world.player.combat.finished.connect(_trace_finish)
	player_dice_tray.roll_started.connect(_trace_roll)
	enemy_dice_tray.roll_started.connect(_trace_roll)
	room_hud._refresh()
	print("LIVE_BREWER_READY: monstruo al norte, retrato activa Furia una vez por mazmorra.")


func _trace_finish(result: String) -> void:
	print("LIVE_BREWER_FINISH outcome=", result, " used=", Game.character.brewer_fury_used, " enemy_health=", world.player.combat.enemy_health, " round=", world.player.combat.round_number, " treasure=", world.player._encounter_cell.treasures_remaining, " killed=", world.level.metadata.monsters[7].killed, " health=", world.player.combat.health)


func _trace_roll() -> void:
	print("LIVE_BREWER_DICE_REQUEST treasure=", world.player.chest_roll_pending, " combat_round=", world.player.combat.round_pending)
