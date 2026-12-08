class_name PauseMenuPreview
extends StingSwordPreview


func _ready() -> void:
	super._ready()
	(get_node("%MenuButton") as Button).pressed.connect(_trace_state)
	level_actions.pause_menu.close_requested.connect(_trace_state)
	level_actions.pause_menu.menu_requested.connect(_trace_state)
	level_actions.pause_menu.save_button.pressed.connect(_trace_state)
	level_actions.pause_menu.load_button.pressed.connect(_trace_state)
	level_actions.pause_menu.volume_slider.value_changed.connect(_trace_volume)
	level_actions.confirmation.canceled.connect(_trace_state)
	print("LIVE_PAUSE_READY esc_action=", InputMap.has_action("return_to_menu"))


func _input(event: InputEvent) -> void:
	# The editor's synthetic inputs cannot click the OS title bar.
	if event is InputEventKey and event.keycode == KEY_K and event.pressed and not event.echo:
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)


func _trace_state() -> void:
	print("LIVE_PAUSE_STATE visible=", level_actions.pause_menu.visible, " paused=", get_tree().paused, " confirmation=", level_actions.confirmation.visible, " health=", world.player.combat.health, " inventory=", Game.character.inventory)


func _trace_volume(value: float) -> void:
	print("LIVE_PAUSE_VOLUME percent=", value, " master=", AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Master")), " paused=", get_tree().paused)
