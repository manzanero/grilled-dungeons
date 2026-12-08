class_name ArcherAbilityPreview
extends StingSwordPreview


func _enter_tree() -> void:
	Game.create_character("Arquero de prueba", 4, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	Game.add_object(ObjectCatalog.Objects.BOW)
	player_hud._inventory_cards[1].activation_button.name = "ArcherBowButton"
	player_hud.character_button.name = "ArcherPassiveButton"
	player_dice_tray.result_ready.connect(_trace_archer)
	print("LIVE_ARCHER_READY base_bonus=", Game.character.base_bonus, " bow_damage_bonus=", Game.ranged_damage_bonus(ObjectCatalog.Objects.BOW))


func _trace_archer(values: Array[int]) -> void:
	if values.size() == 1:
		print("LIVE_ARCHER_SHOT real_faces=", values, " formula=", player_dice_tray.values_label.get_parsed_text(), " enemy_health=", world.player.combat.enemy_health, " round=", world.player.combat.round_number, " base_bonus=", Game.character.base_bonus)
