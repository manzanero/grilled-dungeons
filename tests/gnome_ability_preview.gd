class_name GnomeAbilityPreview
extends DungeonUi

var rejection_count: int = 0


func _enter_tree() -> void:
	Game.create_character("Gnomo de prueba", 0, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	player_hud.character_button.name = "ArchetypeAbilityButton"
	Game.events.log_added.connect(_trace_rejection)
	player_hud.ability_details.visibility_changed.connect(_trace_details)
	print("LIVE_GNOME_READY base_bonus=", Game.character.base_bonus, " hud_bonus=", player_hud.bonus_label.text)


func _trace_rejection(level: int, _message: String) -> void:
	if level != Log.Level.WARNING:
		return
	rejection_count += 1
	var logger: Log = get_node("Log") as Log
	print("LIVE_GNOME_REJECT count=", rejection_count, " base_bonus=", Game.character.base_bonus, " sound_playing=", logger.error_sound.playing, " sound=", logger.error_sound.stream.resource_path)


func _trace_details() -> void:
	if not is_inside_tree():
		return
	print("LIVE_GNOME_DETAILS visible=", player_hud.ability_details.visible, " description=", player_hud.ability_details.description.text, " rejections=", rejection_count, " base_bonus=", Game.character.base_bonus)
