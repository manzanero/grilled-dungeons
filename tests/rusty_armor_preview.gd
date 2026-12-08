class_name RustyArmorPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.RUSTY_ARMOR)
	player_hud._inventory_cards[0].activation_button.name = "RustyArmorButton"
	Game.events.inventory_changed.connect(_inventory_trace)
	world.player.combat.finished.connect(_finished_trace)


func _trace(values: Array[int]) -> void:
	print("LIVE_RUSTY_ROUND red=", values, " round=", world.player.combat.round_number, " protection=", world.player.combat.last_round.get("protection", -1), " armor=", Game.character.armor, " owned=", ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory)


func _inventory_trace() -> void:
	print("LIVE_RUSTY_INVENTORY owned=", ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory, " armor=", Game.character.armor, " combat=", world.player.combat.active)


func _finished_trace(outcome: String) -> void:
	print("LIVE_RUSTY_FINISHED outcome=", outcome, " owned=", ObjectCatalog.Objects.RUSTY_ARMOR in Game.character.inventory, " armor=", Game.character.armor, " health=", world.player.combat.health)
