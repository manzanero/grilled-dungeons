class_name PreviewRangedFlow
extends DungeonUi
## Live verification: actual physical room, monster, attack and combat dice.


func _enter_tree() -> void:
	Game.create_character("Preview a distancia", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	Game.character.base_bonus = 0


func _ready() -> void:
	super._ready()
	var player: Player = world.player
	for cell: Cell in world.level.cells.values():
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	player.grid_position = Vector2i(3, 6)
	player.current_cell = world.level.cells[player.grid_position]
	world.level.current_cell = player.current_cell
	player.global_position = player.current_cell.global_position
	player._destination = player.grid_position
	player._destination_position = player.global_position
	player._visited_cells.clear()
	player._visited_cells.append(player.current_cell)
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.add_object(ObjectCatalog.Objects.BOW)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	Game.events.equipment_changed.emit()
	player.cell_changed.emit(player.current_cell)
	for entry: Dictionary in world.level.metadata.rooms.values():
		entry.index = 4
		entry.content = RoomCatalog.RoomContent.MONSTER
		entry.count = 0
		entry.used = 0
		entry.consumed = 0
	for entry: Dictionary in world.level.metadata.monsters.values():
		entry.index = 1
		entry.count = 0
		entry.used = 0
		entry.killed = 0
	world.construction.cell_built.connect(_on_built)
	player_dice_tray.roll_started.connect(_on_roll)
	player_dice_tray.result_ready.connect(_on_values)
	player.combat.round_requested.connect(_on_round)
	Game.events.log_added.connect(_on_log)
	var target: Cell = world.level.cells[player.grid_position + Vector2i.UP]
	target.initialize(4, 0, false)
	world.construction.begin(Vector2i.UP)
	print("LIVE_PREVIEW_FLOW selecting with physical dice; click bow or fireball when preview is ready.")


func _on_values(values: Array[int]) -> void:
	print("LIVE_PREVIEW_VALUES values=", values, " building=", world.player.is_building, " ranged=", world.player.ranged_roll_pending, " combat=", world.player.combat.active)
	if world.player.is_building:
		print("LIVE_PREVIEW_READY monster=", world.construction.preview.monster.name, " midpoint=", world.player.global_position)


func _on_built(cell: Cell) -> void:
	print("LIVE_PREVIEW_COMMITTED revealed=", cell.is_revealed, " monster=", cell.monster.name, " ranged=", world.player.ranged_roll_pending, " combat=", world.player.combat.active)


func _on_roll() -> void:
	print("LIVE_PREVIEW_ROLL count=", player_dice_tray._count, " building=", world.player.is_building, " ranged=", world.player.ranged_roll_pending, " combat=", world.player.combat.active)


func _on_round() -> void:
	print("LIVE_PREVIEW_AUTO_ROUND health=", world.player.combat.enemy_health, " round=", world.player.combat.round_number, " building=", world.player.is_building, " ranged=", world.player.ranged_roll_pending)


func _on_log(level: int, message: String) -> void:
	if level == Log.Level.WARNING:
		print("LIVE_PREVIEW_REJECT ", message, " ranged=", world.player.ranged_roll_pending, " combat=", world.player.combat.active)
