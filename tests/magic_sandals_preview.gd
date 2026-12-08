class_name MagicSandalsPreview
extends DungeonUi

var _start: Vector2i


func _enter_tree() -> void:
	Game.create_character("Prueba de sandalias", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 1
	Game.character.max_health = 99
	# Guarantee a mortal round regardless of the physical dice faces.
	Game.character.base_bonus = -100


func _ready() -> void:
	super._ready()
	_start = world.player.grid_position
	for step: int in range(2):
		var cell: Cell = world.level.cells[_start + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var target: Cell = world.level.cells[_start + Vector2i.UP]
	target.monster = MonsterCatalog.get_by_index(1)
	target.room_content = RoomCatalog.RoomContent.MONSTER
	target.monster_roll = 7
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.character.has_ring = true
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.MAGIC_SANDALS)
	player_hud._inventory_cards[0].activation_button.name = "WearSandalsButton"
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	player_dice_tray.result_ready.connect(_trace.bind(false))
	enemy_dice_tray.result_ready.connect(_trace.bind(true))
	world.player.sandals_activated.connect(_rescued)
	room_hud._refresh()


func _trace(values: Array[int], red: bool) -> void:
	print("LIVE_SANDALS ", "RED" if red else "BLUE", " faces=", values, " health=", world.player.combat.health, " outcome=", world.player.combat.outcome)


func _rescued() -> void:
	_report.call_deferred()


func _report() -> void:
	print("LIVE_SANDALS_RESCUED start=", world.player.grid_position == _start, " health=", world.player.combat.health, " consumed=", ObjectCatalog.Objects.MAGIC_SANDALS not in Game.character.inventory, " ring=", Game.character.has_ring, " combat=", world.player.combat.active, " defeat=", level_actions.defeat.visible, " paused=", get_tree().paused)
