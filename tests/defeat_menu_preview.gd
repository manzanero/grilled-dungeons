class_name DefeatMenuPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	_die.call_deferred()


func _die() -> void:
	world.player.combat.apply_environment_damage(world.player.combat.health, "Muerte de prueba")
	_report.call_deferred()


func _report() -> void:
	var buttons: PackedStringArray = []
	for child: Node in level_actions.defeat.get_ok_button().get_parent().get_children():
		if child is Button and (child as Button).visible:
			buttons.append((child as Button).text)
	print("LIVE_DEFEAT health=", world.player.combat.health, " popup=", level_actions.defeat.visible, " buttons=", buttons, " paused=", get_tree().paused, " penalty_phase=", level_actions.abandonment.phase)
