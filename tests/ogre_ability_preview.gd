class_name OgreAbilityPreview
extends StingSwordPreview

var _health_before: int = 99


func _enter_tree() -> void:
	Game.create_character("Matón de prueba", 7, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	Game.remove_object(ObjectCatalog.Objects.STING_SWORD)
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
	Game.add_object(ObjectCatalog.Objects.MAGIC_ARMOR)
	player_hud.character_button.name = "OgrePassiveButton"
	player_hud._inventory_cards[0].activation_button.name = "OgreForbiddenSpellButton"
	player_hud._inventory_cards[1].activation_button.name = "OgreEquipArmorButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 500, 2, 30, MonsterCatalog.get_by_index(1).texture_path)
	world.player.move_to_adjacent(Vector2i.UP)
	world.player._process(100.0)
	enemy_dice_tray.result_ready.connect(_trace_ogre)
	print("LIVE_OGRE_READY base_armor=", Game.character.base_armor, " protection=", Game.total_armor(), " HUD=", player_hud.armor_label.text)


func _trace_ogre(_values: Array[int]) -> void:
	var result: Dictionary = world.player.combat.last_round
	if result.is_empty():
		return
	print("LIVE_OGRE blue=", result.player_dice, " red=", result.monster_dice, " player_total=", result.player_total, " enemy_total=", result.monster_total, " protection=", result.protection, " damage=", result.damage_to_player, " health_before=", _health_before, " health_after=", world.player.combat.health, " HUD_armor=", player_hud.armor_label.text, " fireball_preserved=", Game.has_object(ObjectCatalog.Objects.FIRE_BALL))
	_health_before = world.player.combat.health
