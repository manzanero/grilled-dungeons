class_name FuryPotionPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de furia"
	Game.character.base_bonus = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.FURY_POTION)
	player_hud._inventory_cards[0].activation_button.name = "DrinkFuryButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster.max_health = 200
	target.monster.bonus = 4
	world.player.combat.changed.connect(_state_trace)
	world.player.combat.finished.connect(_end_trace)
	room_hud._refresh()


func _state_trace() -> void:
	var combat: CombatEncounter = world.player.combat
	print("LIVE_FURY_STATE active=", combat.fury_active, " bonus=", combat.player_bonus, " hud=", player_hud.bonus_label.text, " remaining=", Game.character.inventory.count(ObjectCatalog.Objects.FURY_POTION), " pending=", combat.round_pending)


func _trace(values: Array[int]) -> void:
	print("LIVE_FURY_ROUND result=", world.player.combat.last_round, " red_physical=", values, " blue_label=", player_dice_tray.values_label.get_parsed_text())


func _end_trace(outcome: String) -> void:
	print("LIVE_FURY_END outcome=", outcome, " bonus=", world.player.combat.player_bonus, " active=", world.player.combat.fury_active, " hud=", player_hud.bonus_label.text)
