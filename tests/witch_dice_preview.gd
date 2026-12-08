class_name WitchDicePreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	Game.character.name = "Prueba de dados de bruja"
	Game.character.base_bonus = 0
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT)
	Game.add_object(ObjectCatalog.Objects.WITCH_DICE)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	# A test-only bonus guarantees both decisions for any physical outcome.
	target.monster.bonus = 20
	damage_choice.about_to_popup.connect(_popup_trace.bind("protecciones"))
	world.player.combat.changed.connect(_resolved_trace)
	room_hud._refresh()


func _popup_trace(kind: String) -> void:
	print("LIVE_WITCH_OFFER kind=", kind, " pendant_pending=", luck_pendant.pending, " witch_pending=", combat_dice_sequence.witch.pending, " blue=", player_dice_tray.last_values, " red=", enemy_dice_tray.last_values, " health=", world.player.combat.health)


func _trace(values: Array[int]) -> void:
	print("LIVE_WITCH_RED red=", values, " round=", world.player.combat.round_number, " blue=", player_dice_tray.last_values)


func _resolved_trace() -> void:
	if world.player.combat.round_number == 0:
		return
	print("LIVE_WITCH_RESOLVED result=", world.player.combat.last_round, " owned=", ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory, " health=", world.player.combat.health, " round=", world.player.combat.round_number)
