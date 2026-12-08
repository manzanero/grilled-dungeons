class_name InvisibilityCloakPreview
extends StingSwordPreview

func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de capa"
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.INVISIBILITY_CLOAK)
	Game.add_object(ObjectCatalog.Objects.RUSTY_ARMOR)
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	Game.equip_object(ObjectCatalog.Objects.RUSTY_ARMOR)
	player_hud._inventory_cards[0].activation_button.name = "UseCloakButton"
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián con tesoro", 200, 2, 4, MonsterCatalog.get_by_index(1).texture_path)
	target.monster.treassure = 2
	player_dice_tray.result_ready.connect(_trace_blue)
	world.player.combat.finished.connect(_trace_end)
	room_hud._refresh()


func _trace_blue(values: Array[int]) -> void:
	print("LIVE_CLOAK_BLUE values=", values, " count=", player_dice_tray._count, " round=", world.player.combat.round_number, " active=", world.player.combat.active, " health=", world.player.combat.health)


func _trace(values: Array[int]) -> void:
	print("LIVE_CLOAK_AUTO_ROUND blue=", world.player.combat.last_round.get("player_dice", []), " red=", values, " round=", world.player.combat.round_number, " bear=", Game.character.has_bear, " armor=", ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory)


func _trace_end(outcome: String) -> void:
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	print("LIVE_CLOAK_END outcome=", outcome, " hp=", world.player.combat.health, " bear=", Game.character.has_bear, " armor=", ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory, " cloak=", ObjectCatalog.Objects.INVISIBILITY_CLOAK in Game.character.inventory, " monster=", target.get_encounter(), " treasure=", target.treasures_remaining)
