class_name MagicRingPreview
extends StingSwordPreview

func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de anillo"
	Game.character.max_health = 10
	Game.character.health = 6
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.IRON_AXE)
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = null
	target.room_content = RoomCatalog.RoomContent.EMPTY
	target.has_ring = true
	player_hud.ring_card.activation_button.name = "InspectRingButton"
	player_hud.object_details.close_button.name = "CloseRingDetailsButton"
	player_dice_tray.result_ready.connect(_trace_ring)
	player_hud.object_details.visibility_changed.connect(_trace_details)
	world.player.cell_changed.connect(_trace_cell)
	room_hud._refresh()


func _trace_details() -> void:
	print("LIVE_RING_DETAILS visible=", player_hud.object_details.visible)


func _trace_cell(cell: Cell) -> void:
	print("LIVE_RING_CELL cell=", cell.grid_position, " hp=", Game.character.health, "/", Game.character.max_health, " bonus=", Game.character.ring_health_bonus)


func _trace_ring(values: Array[int]) -> void:
	print("LIVE_RING values=", values, " health=", Game.character.health, "/", Game.character.max_health, " missing=", int(Game.character.max_health) - int(Game.character.health), " bonus=", Game.character.ring_health_bonus, " owned=", Game.has_object(ObjectCatalog.Objects.RING), " card=", player_hud.ring_card.visible, " bar=", player_hud.health_bar.value, "/", player_hud.health_bar.max_value, " inventory=", Game.character.inventory)
