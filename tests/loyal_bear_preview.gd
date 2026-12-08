class_name LoyalBearPreview
extends StingSwordPreview

var _escape_health: int = -1


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de Oso leal"
	Game.character.base_bonus = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION)
	player_hud.bears_card.activation_button.name = "BearPassiveButton"
	player_hud._inventory_cards[0].activation_button.name = "DrinkStrengthButton"
	player_hud.object_details.close_button.name = "CloseBearDetailsButton"
	player_hud.object_details.discard_button.name = "DiscardBearButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 200, 2, 4, MonsterCatalog.get_by_index(1).texture_path)
	world.player.escape_requested.connect(_escape_trace)
	world.player.combat.finished.connect(_finish_trace)
	room_hud._refresh()


func _trace(values: Array[int]) -> void:
	print("LIVE_BEAR_ROUND blue=", world.player.combat.last_round.get("player_dice", []), " red=", values, " count=", world.player.combat.player_dice_count, " health=", world.player.combat.health, " owned=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR), " card=", player_hud.bears_card.visible, " inventory=", Game.character.inventory)


func _escape_trace() -> void:
	_escape_health = world.player.combat.health
	print("LIVE_BEAR_CONFIRM text=", escape_confirmation.dialog_text, " health=", _escape_health, " paused=", get_tree().paused)


func _finish_trace(outcome: String) -> void:
	print("LIVE_BEAR_END outcome=", outcome, " before=", _escape_health, " after=", world.player.combat.health, " bear=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR), " card=", player_hud.bears_card.visible)
