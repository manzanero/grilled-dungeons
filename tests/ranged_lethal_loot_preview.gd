class_name RangedLethalLootPreview
extends RangedAttackPreview


func _enter_tree() -> void:
	lethal_target = true
	super._enter_tree()
