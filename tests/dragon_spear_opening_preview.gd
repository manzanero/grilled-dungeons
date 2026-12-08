class_name DragonSpearOpeningPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = null
	target.is_exit = true
	target.dragon_cleared = false
	Game.character.has_ring = true
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.DRAGON_SPEAR)
	player_hud._inventory_cards[0].activation_button.name = "OpeningDragonSpearButton"
	player_dice_tray.result_ready.connect(_trace_spear)
	room_hud._refresh()
	print("LIVE_DRAGON_SPEAR_READY: dragon at northern exit, spear in inventory.")


func _trace_spear(values: Array[int]) -> void:
	print("LIVE_DRAGON_SPEAR_RESULT physical=", values, " opener_used=", world.player.combat.opening_shot_used, " round=", world.player.combat.round_number, " enemy_health=", world.player.combat.enemy_health, " spear_owned=", Game.has_object(ObjectCatalog.Objects.DRAGON_SPEAR), " same_dragon=", world.player._encounter_cell.get_encounter() == world.player.combat.enemy)
