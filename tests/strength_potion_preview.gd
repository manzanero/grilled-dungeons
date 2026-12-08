class_name StrengthPotionPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de fuerza"
	Game.character.base_bonus = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION)
	Game.add_object(ObjectCatalog.Objects.HEALTH_POTION)
	Game.events.inventory_changed.connect(_label_buttons)
	_label_buttons()
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster.max_health = 200
	world.player.combat.changed.connect(_state_trace)
	world.player.combat.finished.connect(_end_trace)
	room_hud._refresh()


func _label_buttons() -> void:
	for slot: int in range(player_hud._inventory_cards.size()):
		var card: ObjectCard = player_hud._inventory_cards[slot]
		var button_name: String = "PotionSlot%dButton" % slot
		if card.visible and card.object_index == ObjectCatalog.Objects.STRENGTH_POTION:
			button_name = "DrinkStrengthButton"
		elif card.visible and card.object_index == ObjectCatalog.Objects.HEALTH_POTION:
			button_name = "DrinkHealthButton"
		card.activation_button.name = button_name


func _state_trace() -> void:
	print("LIVE_STRENGTH_STATE dice=", world.player.combat.player_dice_count, " remaining=", Game.character.inventory.count(ObjectCatalog.Objects.STRENGTH_POTION), " pending=", world.player.combat.round_pending, " round=", world.player.combat.round_number, " health=", world.player.combat.health)


func _trace(values: Array[int]) -> void:
	print("LIVE_STRENGTH_ROUND result=", world.player.combat.last_round, " physical_blue=", player_dice_tray.roller.dices.size(), " effect=", world.player.combat.strength_dice, " red=", values)


func _end_trace(result: String) -> void:
	print("LIVE_STRENGTH_END outcome=", result, " dice=", world.player.combat.player_dice_count, " remaining=", Game.character.inventory.count(ObjectCatalog.Objects.STRENGTH_POTION))
