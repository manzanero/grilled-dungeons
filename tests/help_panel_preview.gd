class_name HelpPanelPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Prueba de ayuda", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	hide_help_button.toggled.connect(_trace_toggle)
	_trace_layout.call_deferred()


func _trace_toggle(_shown: bool) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_trace_layout()


func _trace_layout() -> void:
	var left: VirtualJoystick = get_node("%VirtualJoystickLeft") as VirtualJoystick
	var right: VirtualJoystick = get_node("%VirtualJoystickRight") as VirtualJoystick
	print("LIVE_HELP shown=", help_panel.visible, " world_height=", world_area.size.y, " arrow=", hide_help_button.offset_transform_rotation, " button_y=", hide_help_button.global_position.y, " controls_visible=", hide_help_button.is_visible_in_tree() and left.is_visible_in_tree() and right.is_visible_in_tree())
