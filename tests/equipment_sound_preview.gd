class_name EquipmentSoundPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Prueba de equipo", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	Game.refresh_stats()
	Game.events.equipment_changed.emit()
	var card: ObjectCard = player_hud._inventory_cards[0]
	card.activation_button.name = "EquipmentSoundTestButton"
	card.activation_button.pressed.connect(_trace_click)
	print("LIVE_EQUIPMENT_AUDIO_READY")


func _trace_click() -> void:
	var sound: AudioStreamPlayer = player_hud.equipment_sound
	print("LIVE_EQUIPMENT_AUDIO equipped=", ObjectCatalog.Objects.STING_SWORD in Game.character.equipment.values(), " stream=", sound.stream.resource_path if sound.stream != null else "none", " playing=", sound.playing)
