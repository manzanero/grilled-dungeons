class_name ObjectCard
extends PanelContainer

signal equipped(index: int, is_equipped: bool)
signal inspection_requested(index: int)
signal pickup_requested(index: int)
signal passive_clicked()

var room_item: bool = false
var inspection_only: bool = false
var activation_locked: bool = false

const HOLD_SECONDS = 0.5

var _hold_timer: Timer
var _holding: bool = false
var _suppress_click: bool = false

@onready var name_label: Label = %NameLabel
@onready var object_texture_rect: TextureRect = %ObjectTextureRect
@onready var hand_1_texture_rect: TextureRect = %Hand1TextureRect
@onready var hand_2_texture_rect: TextureRect = %Hand2TextureRect
@onready var armor_texture_rect: TextureRect = %ArmorTextureRect
@onready var shoes_texture_rect: TextureRect = %ShoesTextureRect
@onready var magic_texture_rect: TextureRect = %MagicTextureRect
@onready var activation_button: Button = %ActivationButton
@onready var ranged_texture_rect: TextureRect = %RangedTextureRect
@onready var ranged_init_label: Label = %RangedInitLabel
@onready var ranged_label: Label = %RangedLabel


var activated: bool = false:
	set(value):
		activated = value
		activation_button.set_pressed_no_signal(value)

var object_index: ObjectCatalog.Objects = ObjectCatalog.Objects.ROCK_TRAP:
	set(value):
		object_index = value
		_refresh_object()

var _equipation_type: ObjectCatalog.EquipationType = ObjectCatalog.EquipationType.NONE
var _ranged: bool = false
var _magic: bool = false


func _ready() -> void:
	activation_button.set_pressed_no_signal(activated)
	activation_button.pressed.connect(_on_activation_button_pressed)
	activation_button.gui_input.connect(_on_activation_gui_input)
	activation_button.mouse_exited.connect(_cancel_hold)
	visibility_changed.connect(_on_card_visibility_changed)
	_hold_timer = Timer.new()
	_hold_timer.name = "InspectionHoldTimer"
	_hold_timer.one_shot = true
	_hold_timer.wait_time = HOLD_SECONDS
	add_child(_hold_timer)
	_hold_timer.timeout.connect(_on_hold_timeout)
	_refresh_object()


func set_activation_locked(locked: bool) -> void:
	if activation_locked == locked:
		return
	activation_locked = locked
	if locked:
		var was_holding: bool = _holding
		_cancel_hold()
		_suppress_click = true
		if was_holding:
			# Cancel an existing physical press, restoring its look in this same call.
			activation_button.disabled = true
			activation_button.disabled = false
		activation_button.set_pressed_no_signal(activated)
	# Ignore new presses without switching to the disabled visual style.
	activation_button.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if activation_locked and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		accept_event() # A blocked inventory click must not reach the map.


func _on_activation_button_pressed() -> void:
	_cancel_hold()
	if _suppress_click or activation_locked or activation_button.disabled:
		activation_button.set_pressed_no_signal(activated)
		return
	if inspection_only:
		activated = false
		passive_clicked.emit()
		return
	if room_item:
		activated = false
		pickup_requested.emit(object_index)
		return
	activated = not activated
	equipped.emit(object_index, activated)


func _on_activation_gui_input(event: InputEvent) -> void:
	# Keyboard activation must also clear the suppression left by inspection/hiding.
	if event is InputEventKey and event.is_action_pressed("ui_accept") and not activation_locked:
		_suppress_click = false
	# Toggle-button signals describe toggling, not physical holding when equipped.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.canceled:
			_on_hold_started()
		else:
			_cancel_hold()


func _on_hold_started() -> void:
	if activation_locked:
		return
	_suppress_click = false
	_holding = true
	_hold_timer.start()


func _cancel_hold() -> void:
	_holding = false
	if is_instance_valid(_hold_timer):
		_hold_timer.stop()


func _on_hold_timeout() -> void:
	if not _holding or not is_visible_in_tree() or activation_locked or activation_button.disabled:
		return
	_cancel_hold()
	_suppress_click = true
	# The modal captures mouse-up. Clear BaseButton's physical press first;
	# restoring the toggle alone does not clear its held-down draw state.
	activation_button.disabled = true
	activation_button.disabled = false
	activation_button.set_pressed_no_signal(activated)
	inspection_requested.emit(object_index)


func _on_card_visibility_changed() -> void:
	if not is_visible_in_tree():
		_cancel_hold()
		_suppress_click = true


func initialize(new_object_index: ObjectCatalog.Objects, new_activated: bool = false) -> void:
	if new_object_index != object_index:
		_cancel_hold()
		_suppress_click = true
	object_index = new_object_index
	activated = new_activated


func _refresh_object() -> void:
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(object_index)
	name_label.text = definition.name
	object_texture_rect.texture = ObjectCatalog.get_texture(object_index)
	_equipation_type = definition.equipation_type
	_magic = definition.is_magic
	_ranged = definition.use_range > 0
	ranged_label.text = str(definition.use_range)
	_refresh_equipment()


func _refresh_equipment() -> void:
	hand_1_texture_rect.visible = _equipation_type in [ObjectCatalog.EquipationType.ONE_HANDED, ObjectCatalog.EquipationType.TWO_HANDED]
	hand_2_texture_rect.visible = _equipation_type == ObjectCatalog.EquipationType.TWO_HANDED
	armor_texture_rect.visible = _equipation_type == ObjectCatalog.EquipationType.ARMOR
	shoes_texture_rect.visible = _equipation_type == ObjectCatalog.EquipationType.SHOES
	magic_texture_rect.visible = _magic
	ranged_init_label.visible = _ranged
	ranged_label.visible = _ranged
	ranged_texture_rect.visible = _ranged
	
	if Game.character.equipment.get("hand_2") == object_index:
		hand_2_texture_rect.visible = true
		if Game.character.equipment.get("hand_1") != object_index:
			hand_1_texture_rect.visible = false
