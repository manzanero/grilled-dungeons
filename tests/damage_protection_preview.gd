class_name DamageProtectionPreview
extends WitchDicePreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de protecciones"
	Game.add_object(ObjectCatalog.Objects.DRAGON_SONG)
	damage_choice.about_to_popup.connect(_choice_trace)


func _choice_trace() -> void:
	print("LIVE_PROTECTION options=", damage_choice.options, " message=", damage_choice.dialog_text, " health=", world.player.combat.health)
