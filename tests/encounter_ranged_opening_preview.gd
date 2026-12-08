class_name EncounterRangedOpeningPreview
extends StingSwordPreview

var _round_reported: bool = false


func _ready() -> void:
	super._ready()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	Game.add_object(ObjectCatalog.Objects.BOW)
	Game.equip_object(ObjectCatalog.Objects.STING_SWORD)
	player_hud._inventory_cards[1].activation_button.name = "OpeningBowButton"
	world.player.combat.changed.connect(_report_round)
	player_dice_tray.roll_started.connect(_report_request)
	player_dice_tray.result_ready.connect(_report_result)
	enemy_dice_tray.result_ready.connect(_report_result)
	print("LIVE_OPENING_READY: ordinary encounter north; bow in inventory, sting sword equipped.")


func _report_request() -> void:
	print("LIVE_OPENING_REQUEST dice=", player_dice_tray._count, " ranged_pending=", world.player.ranged_roll_pending, " round=", world.player.combat.round_number, " hands=", Game.character.equipment)


func _report_result(values: Array[int]) -> void:
	print("LIVE_OPENING_RESULT physical=", values, " opener_used=", world.player.combat.opening_shot_used, " round=", world.player.combat.round_number, " enemy_health=", world.player.combat.enemy_health, " hands=", Game.character.equipment)


func _report_round() -> void:
	if world.player.combat.round_number == 1 and not _round_reported:
		_round_reported = true
		print("LIVE_OPENING_ROUND_RESOLVED history=", world.player.combat.last_round, " restored=", Game.character.equipment, " lock=", world.player.ranged_equipment_locked)
