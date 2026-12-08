class_name DungeonPauseMenu
extends CanvasLayer

signal close_requested()
signal menu_requested()
signal help_requested()
signal qa_requested()

var _qa_hold: Timer
var _qa_pointer: int = -2
@onready var _title: Label = %Title

@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_label: Label = %VolumeValue
@onready var close_button: Button = %ClosePauseMenuButton
@onready var help_button: Button = %HelpButton
@onready var _sliders: Array[HSlider] = [volume_slider, %VolumeRow2.get_node("VolumeSlider"), %VolumeRow3.get_node("VolumeSlider")]
@onready var _values: Array[Label] = [volume_label, %VolumeRow2.get_node("VolumeValue"), %VolumeRow3.get_node("VolumeValue")]
@onready var return_button: Button = %ReturnToMenuButton2
@onready var save_button: Button = %SaveGameButton
@onready var load_button: Button = %LoadGameButton


func _ready() -> void:
	for index: int in range(_sliders.size()):
		_sliders[index].value_changed.connect(_on_volume_changed.bind(index))
	help_button.pressed.connect(help_requested.emit)
	close_button.pressed.connect(_request_close)
	return_button.pressed.connect(_request_menu)
	if Game.qa_tools_enabled():
		_setup_qa_gesture()
	hide()


func _setup_qa_gesture() -> void:
	_qa_hold = Timer.new()
	_qa_hold.one_shot = true
	_qa_hold.wait_time = 2.0
	_qa_hold.ignore_time_scale = true
	add_child(_qa_hold)
	_qa_hold.timeout.connect(_open_qa_after_hold)
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	_title.gui_input.connect(_on_qa_title_input)
	_title.mouse_exited.connect(_cancel_mouse_hold)
	visibility_changed.connect(_cancel_qa_hold)
	get_window().focus_exited.connect(_cancel_qa_hold)


func _on_qa_title_input(event: InputEvent) -> void:
	if not visible or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.canceled:
			_start_qa_hold(-1)
		elif _qa_pointer == -1:
			_cancel_qa_hold()
	elif event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_start_qa_hold(event.index)
		elif _qa_pointer == event.index:
			_cancel_qa_hold()
	elif event is InputEventScreenDrag and _qa_pointer == event.index:
		if not Rect2(Vector2.ZERO, _title.size).has_point(event.position):
			_cancel_qa_hold()


func _start_qa_hold(pointer: int) -> void:
	if _qa_pointer == -2:
		_qa_pointer = pointer
		_qa_hold.start()


func _cancel_mouse_hold() -> void:
	if _qa_pointer == -1:
		_cancel_qa_hold()


func _cancel_qa_hold() -> void:
	_qa_pointer = -2
	_qa_hold.stop()


func _open_qa_after_hold() -> void:
	var was_holding: bool = _qa_pointer != -2
	_cancel_qa_hold()
	if was_holding and visible:
		qa_requested.emit()


func open() -> void:
	for index: int in range(_sliders.size()):
		var bus: StringName = PlayerPreferences.BUSES[index]
		var percent: float = PlayerPreferences.volume(bus)
		_sliders[index].set_value_no_signal(percent)
		_update_volume_label(percent, index)
	show()
	close_button.grab_focus()


func _on_volume_changed(percent: float, index: int) -> void:
	PlayerPreferences.change_volume(PlayerPreferences.BUSES[index], percent)
	_update_volume_label(percent, index)


func _update_volume_label(percent: float, index: int) -> void:
	_values[index].text = "%d%%" % roundi(percent)


func _request_close() -> void:
	close_requested.emit()


func _request_menu() -> void:
	menu_requested.emit()
