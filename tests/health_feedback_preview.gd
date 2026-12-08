class_name HealthFeedbackPreview
extends HealingPoolPreview

@export var enemy_mode: bool = false
var elapsed: float = 0.0


func _ready() -> void:
	super._ready()
	if enemy_mode:
		var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
		target.room_content = RoomCatalog.RoomContent.MONSTER
		target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 60, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
		room_hud._refresh()
	world.health_feedback.feedback_started.connect(_trace_feedback)


func _process(delta: float) -> void:
	elapsed += delta


func _trace_feedback(kind: StringName, amount: int, anchor: Node3D) -> void:
	var feedback: HealthFeedback = world.health_feedback
	var number: HealthFeedback.FloatingNumber = feedback.active.back()
	var before: Vector2 = number.label.position
	print("LIVE_FEEDBACK_VIEWPORTS world=", world.get_viewport().get_visible_rect(), " camera=", world.camera.camera.get_viewport().get_visible_rect(), " overlay=", feedback._overlay.get_viewport().get_visible_rect(), " custom=", (feedback._overlay.get_parent() as CanvasLayer).custom_viewport)
	print("LIVE_FEEDBACK_TRANSFORMS overlay=", feedback._overlay.get_global_transform_with_canvas(), " camera_pos=", world.camera.camera.unproject_position(anchor.global_position + Vector3.UP * 1.3))
	print("LIVE_FEEDBACK t=", elapsed, " kind=", kind, " amount=", amount, " text=", number.label.text, " anchor=", anchor.name, " position=", before, " sound_playing=", feedback.sounds[kind].playing)
	await get_tree().create_timer(0.25).timeout
	if is_instance_valid(number.label):
		print("LIVE_FEEDBACK_MOTION kind=", kind, " y_before=", before.y, " y_after=", number.label.position.y, " age=", number.age)
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(number.label):
		print("LIVE_FEEDBACK_END kind=", kind, " visible=", number.label.visible)
