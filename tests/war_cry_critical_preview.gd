class_name WarCryCriticalPreview
extends StingSwordPreview


func _enter_tree() -> void:
	Game.create_character("Guerrera de prueba", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	Game.remove_object(ObjectCatalog.Objects.STING_SWORD)
	player_hud.character_button.name = "WarCryButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 500, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	world.player.move_to_adjacent(Vector2i.UP)
	world.player._process(100.0)
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	Game.add_object(ObjectCatalog.Objects.STRENGTH_POTION)
	world.player.drink_strength_potion()
	enemy_dice_tray.result_ready.connect(_trace_cry)
	print("LIVE_WAR_CRY_READY bonus=", world.player.combat.player_bonus, " armed=", world.player.combat.war_cry_armed)


func _trace_cry(_values: Array[int]) -> void:
	var result: Dictionary = world.player.combat.last_round
	if result.is_empty():
		return
	print("LIVE_WAR_CRY round=", world.player.combat.round_number, " physical_blue=", result.player_dice, " physical_red=", result.monster_dice, " critical=", result.critical, " cry=", result.war_cry, " multiplier=", result.dice_multiplier, " player_total=", result.player_total, " monster_total=", result.monster_total, " formula=", player_dice_tray.values_label.get_parsed_text(), " armed_after=", world.player.combat.war_cry_armed)
