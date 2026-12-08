class_name MagicSwordPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de Espada mágica"
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.MAGIC_SWORD)
	Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS)
	Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	player_hud._inventory_cards[0].activation_button.name = "EquipMagicSwordButton"
	player_hud._inventory_cards[2].activation_button.name = "EquipMagicShieldButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 1, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	room_hud._refresh()


func _trace(values: Array[int]) -> void:
	print("LIVE_MAGIC_SWORD red=", values, " health=", world.player.combat.health, " hud_health=", player_hud.current_health_label.text, " equipment_bonus=", Game.character.bonus, " sword_equipped=", ObjectCatalog.Objects.MAGIC_SWORD in Game.character.equipment.values(), " shield_equipped=", ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.equipment.values(), " sword_owned=", ObjectCatalog.Objects.MAGIC_SWORD in Game.character.inventory, " outcome=", world.player.combat.outcome)
