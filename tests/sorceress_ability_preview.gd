class_name SorceressAbilityPreview
extends StingSwordPreview


func _enter_tree() -> void:
	Game.create_character("Hechicera de prueba", 6, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	Game.remove_object(ObjectCatalog.Objects.STING_SWORD)
	Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	player_hud.character_button.name = "SorceressBoltButton"
	world.player.move_to_adjacent(Vector2i.UP)
	world.player._process(100.0)
	player_dice_tray.result_ready.connect(_trace_spell)
	print("LIVE_SORCERESS_READY remaining=", Game.character.sorceress_bolts_left, " equipment=", Game.character.equipment)


func _trace_spell(values: Array[int]) -> void:
	if values.size() == 1:
		print("LIVE_SORCERESS_BOLT physical=", values, " formula=", player_dice_tray.values_label.get_parsed_text(), " enemy_health=", world.player.combat.enemy_health, " remaining=", Game.character.sorceress_bolts_left, " round=", world.player.combat.round_number, " equipment=", Game.character.equipment)
