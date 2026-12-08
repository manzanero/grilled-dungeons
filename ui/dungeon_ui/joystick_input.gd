class_name DungeonJoystickInput
extends Node
## VirtualJoystick updates Input state; bridge only real touch frames to gameplay.
## Keyboard events continue through _unhandled_input, so GUI focus is respected.

signal camera_stick_changed(axes: Vector2, delta: float)

var player: Player
var _held: Array[VirtualJoystick] = []
var _touch_frame: int = -1


func bind_controls(new_player: Player, joysticks: Array[VirtualJoystick]) -> void:
	player = new_player
	for joystick: VirtualJoystick in joysticks:
		joystick.pressed.connect(_on_pressed.bind(joystick))
		joystick.released.connect(_on_released.bind(joystick))


func _on_pressed(joystick: VirtualJoystick) -> void:
	if joystick not in _held:
		_held.append(joystick)


func _on_released(_vector: Vector2, joystick: VirtualJoystick) -> void:
	_held.erase(joystick)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_frame = Engine.get_process_frames()


func _process(delta: float) -> void:
	if not is_instance_valid(player) or get_tree().paused:
		return
	var touch_frame: bool = _touch_frame == Engine.get_process_frames()
	var camera_axes: Vector2 = Vector2.ZERO
	for joystick: VirtualJoystick in _held:
		if not is_instance_valid(joystick) or not joystick.is_visible_in_tree():
			continue
		if joystick.action_up == &"camera_zoom_in":
			var axes: Vector2 = Input.get_vector(joystick.action_left, joystick.action_right, joystick.action_up, joystick.action_down, 0.0)
			if absf(axes.y) >= absf(axes.x):
				camera_axes.y = axes.y
			elif player.is_building or player.is_drawing_room:
				var action: StringName = joystick.action_left if axes.x < 0.0 else joystick.action_right
				if touch_frame and Input.is_action_just_pressed(action):
					player.apply_control_action(action)
			else:
				camera_axes.x = axes.x
		elif touch_frame:
			_dispatch_movement(joystick)
	camera_stick_changed.emit(camera_axes, delta)


func _dispatch_movement(joystick: VirtualJoystick) -> void:
	var selected: StringName = &""
	var strongest: float = -1.0
	for action: StringName in [joystick.action_up, joystick.action_down, joystick.action_left, joystick.action_right]:
		if action.is_empty() or not Input.is_action_just_pressed(action):
			continue
		var strength: float = Input.get_action_strength(action)
		if strength > strongest:
			selected = action
			strongest = strength
	if not selected.is_empty():
		player.apply_control_action(selected)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_held.clear()
		_touch_frame = -1
		camera_stick_changed.emit(Vector2.ZERO, 0.0)
