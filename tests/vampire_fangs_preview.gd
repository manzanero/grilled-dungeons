class_name VampireFangsPreview
extends RangedAttackPreview


func _enter_tree() -> void:
	super._enter_tree()
	Game.character.health = 40


func _ready() -> void:
	lethal_target = true
	super._ready()
	Game.add_object(ObjectCatalog.Objects.VAMPIRE_FANGS)
	player_hud._inventory_cards[0].activation_button.name = "ShootFangsBowButton"
	for card: ObjectCard in player_hud._inventory_cards:
		if card.object_index == ObjectCatalog.Objects.VAMPIRE_FANGS:
			card.activation_button.name = "PassiveFangsButton"
	Game.events.log_added.connect(_trace_rejection)


func _trace_rejection(level: int, message: String) -> void:
	if level == Log.Level.WARNING and message.contains("Colmillos de vampiro"):
		print("LIVE_FANGS_PASSIVE_REJECT sound_playing=", (get_node("Log") as Log).error_sound.playing, " health=", Game.character.health, " equipment=", Game.character.equipment)


func _trace(values: Array[int], red: bool) -> void:
	super._trace(values, red)
	print("LIVE_FANGS health=", world.player.combat.health, " retained=", ObjectCatalog.Objects.VAMPIRE_FANGS in Game.character.inventory, " equipment=", Game.character.equipment, " killed=", world.level.metadata.monsters[7].killed, " loot_remaining=", _test_target.treasures_remaining)
