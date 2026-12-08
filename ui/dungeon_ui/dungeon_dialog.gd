class_name DungeonDialog
extends DungeonModal

signal confirmed()
signal canceled()

@export var title: String = ""
@export_multiline var dialog_text: String = ""
@export var ok_button_text: String = "Aceptar"
@export var cancel_button_text: String = ""
@export var panel_width: float = 480.0

@onready var _content: VBoxContainer = $Layer/Shade/Center/Frame/Panel/Margin/Content
@onready var _title_label: Label = %DialogTitle
@onready var _message_label: Label = %DialogMessage
@onready var _ok: Button = %DialogOk
@onready var _cancel: Button = %DialogCancel


func _ready() -> void:
	super._ready()
	_content.custom_minimum_size.x = panel_width
	var extra: Control = _content.get_node("Extra") as Control
	extra.visible = extra.get_child_count() > 0
	_ok.pressed.connect(func() -> void: confirmed.emit())
	_cancel.pressed.connect(func() -> void: canceled.emit())
	dismiss_requested.connect(func() -> void: canceled.emit())


func open() -> void:
	_title_label.text = title
	_message_label.text = dialog_text
	_message_label.visible = not dialog_text.is_empty()
	_ok.text = ok_button_text
	_cancel.text = cancel_button_text
	_cancel.visible = not cancel_button_text.is_empty()
	open_modal([_cancel, _ok], _cancel if _cancel.visible else _ok)


func get_ok_button() -> Button:
	return _ok


func get_cancel_button() -> Button:
	return _cancel
