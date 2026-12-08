class_name DungeonModal
extends Control

signal dismiss_requested()

@export var allow_cancel: bool = true
@export var overlay_layer: int = 70

var _previous_focus: Control
var _buttons: Array[Button] = []
@onready var _layer: CanvasLayer = $Layer


func _ready() -> void:
	_layer.layer = overlay_layer
	add_to_group(&"dungeon_modal")
	visibility_changed.connect(_sync_overlay)
	_sync_overlay()


func open_modal(buttons: Array[Button], preferred: Button) -> void:
	if not visible:
		_previous_focus = get_viewport().gui_get_focus_owner()
	_buttons = buttons
	show()
	if is_instance_valid(preferred) and not preferred.disabled and preferred.is_visible_in_tree():
		preferred.grab_focus()


func _sync_overlay() -> void:
	var shown: bool = is_visible_in_tree()
	_layer.visible = shown
	set_process_input(shown)
	if not shown:
		var focused: Control = get_viewport().gui_get_focus_owner()
		if is_instance_valid(focused) and is_ancestor_of(focused):
			focused.release_focus()
		if is_instance_valid(_previous_focus):
			_restore_focus.call_deferred(weakref(_previous_focus))
		_previous_focus = null


func _restore_focus(reference: WeakRef) -> void:
	# Do not route the closing button's release back to the original control.
	var previous: Control = reference.get_ref() as Control
	if not visible and is_instance_valid(previous) and previous.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		previous.grab_focus()


func _is_covered_by_modal() -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"dungeon_modal"):
		var modal: DungeonModal = node as DungeonModal
		if modal.overlay_layer > overlay_layer and modal.is_visible_in_tree():
			return true
	return false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction):
		return
	if _is_covered_by_modal():
		return
	if event.is_action_pressed("ui_cancel", false):
		get_viewport().set_input_as_handled()
		if allow_cancel:
			dismiss_requested.emit()
		return
	var available: Array[Button] = []
	for button: Button in _buttons:
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
			available.append(button)
	var focus_index: int = available.find(get_viewport().gui_get_focus_owner())
	if event.is_action("ui_accept") and focus_index >= 0:
		return # Let the focused Button handle activation and release normally.
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or available.is_empty():
		return
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		available[posmod(focus_index + 1, available.size())].grab_focus()
	elif event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		available[posmod((focus_index if focus_index >= 0 else 0) - 1, available.size())].grab_focus()
