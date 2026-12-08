class_name DragonScentPotionPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de olor a dragón"
	Game.character.base_bonus = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.DRAGON_SCENT_POTION)
	player_hud._inventory_cards[0].activation_button.name = "DrinkDragonScentButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster.max_health = 200
	target.monster.bonus = 20
	world.player.combat.changed.connect(_state_trace)
	world.player.combat.finished.connect(_end_trace)
	room_hud._refresh()


func _state_trace() -> void:
	var combat: CombatEncounter = world.player.combat
	if combat.enemy == null:
		return
	print("LIVE_SCENT_STATE original_bonus=", combat.enemy.bonus, " effective=", combat.enemy_bonus, " hud=", room_hud.bonus_label.text, " effect=", combat.dragon_scent_active, " remaining=", Game.character.inventory.count(ObjectCatalog.Objects.DRAGON_SCENT_POTION), " pending=", combat.round_pending)


func _trace(values: Array[int]) -> void:
	print("LIVE_SCENT_ROUND result=", world.player.combat.last_round, " red_physical=", values, " red_label=", enemy_dice_tray.values_label.get_parsed_text(), " original_bonus=", world.player.combat.enemy.bonus)


func _end_trace(outcome: String) -> void:
	print("LIVE_SCENT_END outcome=", outcome, " effective_bonus=", world.player.combat.enemy_bonus, " effect=", world.player.combat.dragon_scent_active)
