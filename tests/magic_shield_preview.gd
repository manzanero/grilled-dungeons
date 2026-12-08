class_name MagicShieldPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de Escudo mágico"
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS)
	player_hud._inventory_cards[0].activation_button.name = "EquipMagicShieldButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	# A real physical winning round always kills this test-only 1 HP monster.
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 1, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	room_hud._refresh()


func _trace(values: Array[int]) -> void:
	print("LIVE_MAGIC_SHIELD red=", values, " round=", world.player.combat.round_number, " health=", world.player.combat.health, " armor=", Game.character.armor, " shield_equipped=", ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.equipment.values(), " shield_owned=", ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.inventory, " outcome=", world.player.combat.outcome)
