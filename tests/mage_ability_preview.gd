class_name MageAbilityPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Mago de prueba", 8, 1)
	Game.dungeon_id = 1
	Game.add_object(ObjectCatalog.Objects.FIRE_BALL)


func _ready() -> void:
	super._ready()
	player_hud.character_button.name = "MagePortraitButton"
	Game.events.inventory_changed.connect(_trace_inventory)
	_trace_options.call_deferred()


func _trace_options() -> void:
	print("LIVE_MAGE_OFFERS options=", mage_spell_choice.options, " inventory=", Game.character.inventory, " starting_item=", world.level.metadata.get("starting_item", -1), " paused=", get_tree().paused, " chosen=", Game.character.mage_spell_chosen)


func _trace_inventory() -> void:
	if bool(Game.character.get("mage_spell_chosen", false)):
		print("LIVE_MAGE_SELECTED inventory=", Game.character.inventory, " chosen=", Game.character.mage_spell_chosen, " dice_busy=", player_dice_tray.busy, " equipment=", Game.character.equipment)
		_trace_resume.call_deferred()


func _trace_resume() -> void:
	print("LIVE_MAGE_RESUMED paused=", get_tree().paused, " choice_visible=", mage_spell_choice.visible, " inventory=", Game.character.inventory)
