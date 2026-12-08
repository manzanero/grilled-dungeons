class_name TalkingBootsPreview
extends DungeonUi

var _rolls: int = 0


func _enter_tree() -> void:
	Game.create_character("Prueba de botas", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	for step: int in range(5):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
		if step > 0:
			cell.room_content = (RoomCatalog.RoomContent.SPRING_TRAP + step - 1) as RoomCatalog.RoomContent
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.TALKING_BOOTS)
	player_hud._inventory_cards[0].activation_button.name = "TalkingBootsButton"
	player_dice_tray.roll_started.connect(_on_roll)
	world.player.cell_changed.connect(_arrived)
	room_hud._refresh()


func _on_roll() -> void:
	_rolls += 1


func _arrived(cell: Cell) -> void:
	_report.call_deferred(cell)


func _report(cell: Cell) -> void:
	print("LIVE_BOOTS cell=", cell.grid_position, " trap=", cell.room_content, " health=", world.player.combat.health, " rolls=", _rolls, " pending=", world.player.trap_roll_pending, " equipped=", Game.character.equipment.get("shoes", -1), " retained=", ObjectCatalog.Objects.TALKING_BOOTS in Game.character.inventory)
