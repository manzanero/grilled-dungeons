class_name CombatAnnouncementsPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 500, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	world.combat_announcements.announcement_started.connect(_trace_announcement)
	player_dice_tray.result_ready.connect(_trace_dice.bind(false))
	enemy_dice_tray.result_ready.connect(_trace_dice.bind(true))
	print("LIVE_ANNOUNCEMENTS_READY north=", target.grid_position)


func _trace_announcement(kind: StringName, round_index: int) -> void:
	var feedback: CombatAnnouncements = world.combat_announcements
	var label: Label = feedback.active_label
	var before: Vector2 = label.position
	print("LIVE_ANNOUNCEMENT kind=", kind, " round=", round_index, " text=", label.text, " position=", before, " combat_visible=", feedback.combat_label.visible, " round_visible=", feedback.assault_label.visible)
	await get_tree().create_timer(0.6).timeout
	if feedback.active_label == label and feedback.current_round == round_index:
		print("LIVE_ANNOUNCEMENT_MOTION kind=", kind, " round=", round_index, " y_before=", before.y, " y_after=", label.position.y, " alpha=", label.modulate.a)


func _trace_dice(values: Array[int], enemy: bool) -> void:
	print("LIVE_ANNOUNCEMENT_DICE enemy=", enemy, " physical=", values, " resolved_round=", world.player.combat.round_number, " pending=", world.player.combat.round_pending)
