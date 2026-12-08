class_name RangedHandsPreview
extends RangedAttackPreview


func _ready() -> void:
	super._ready()
	Game.equip_object(ObjectCatalog.Objects.STING_SWORD)
	Game.equip_object(ObjectCatalog.Objects.WOODEN_SHIELD)
	print("ORIGINAL_HANDS=", Game.character.equipment)


func _trace(values: Array[int], red: bool) -> void:
	super._trace(values, red)
	print("HANDS_CHECK round=", world.player.combat.round_number, " pending=", world.player.combat.round_pending, " equipment=", Game.character.equipment)
