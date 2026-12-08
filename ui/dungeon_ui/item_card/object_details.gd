class_name ObjectDetails
extends DungeonModal

var object_index: int = -1
var player: Player
var _room_cell: Cell

@onready var object_name: Label = $Layer/Shade/Center/Frame/Panel/Margin/Content/ObjectName
@onready var object_icon: TextureRect = $Layer/Shade/Center/Frame/Panel/Margin/Content/ObjectIcon
@onready var description: Label = $Layer/Shade/Center/Frame/Panel/Margin/Content/Description
@onready var discard_button: Button = $Layer/Shade/Center/Frame/Panel/Margin/Content/Buttons/DiscardButton
@onready var close_button: Button = $Layer/Shade/Center/Frame/Panel/Margin/Content/Buttons/CloseButton


func _ready() -> void:
	super._ready()
	dismiss_requested.connect(close_details)
	close_button.pressed.connect(close_details)
	discard_button.pressed.connect(_discard_object)
	Game.events.inventory_changed.connect(_on_inventory_changed)


func bind_player(new_player: Player) -> void:
	if is_instance_valid(player):
		player.construction_state_changed.disconnect(_refresh_actions)
		player.combat.changed.disconnect(_refresh_actions)
		player.cell_changed.disconnect(_on_cell_changed)
		player.room_inventory_changed.disconnect(_on_room_inventory_changed)
	player = new_player
	player.construction_state_changed.connect(_refresh_actions)
	player.combat.changed.connect(_refresh_actions)
	player.cell_changed.connect(_on_cell_changed)
	player.room_inventory_changed.connect(_on_room_inventory_changed)


func show_object(index: int) -> void:
	if not Game.has_object(index):
		return
	_room_cell = null
	_show_definition(index)


func show_room_object(index: int, cell: Cell) -> void:
	if not is_instance_valid(player) or not player.can_interact_room_inventory() or player.current_cell != cell or index not in cell.room_inventory:
		return
	_room_cell = cell
	_show_definition(index)


func _show_definition(index: int) -> void:
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	if definition == null:
		return
	object_index = index
	object_name.text = definition.name
	object_icon.texture = ObjectCatalog.get_texture(index)
	description.text = definition.description
	if definition.consumable:
		description.text += "\nUn solo uso."
	if definition.use_range > 0:
		description.text += "\nAlcance: 1–%d." % definition.use_range
	_refresh_actions()
	open_modal([discard_button, close_button], close_button)


func _refresh_actions() -> void:
	discard_button.visible = _room_cell == null and object_index != ObjectCatalog.Objects.RING
	discard_button.disabled = not is_instance_valid(player) or not player.can_drop_object(object_index)
	discard_button.tooltip_text = "Despedir al Oso leal. Se marcha, no cae en la sala." if object_index == ObjectCatalog.Objects.LOYAL_BEAR else "Dejar en la sala. Solo estando parado en su centro y con espacio en la sala."
	if visible and _room_cell != null and (not is_instance_valid(_room_cell) or player.current_cell != _room_cell or not player.can_interact_room_inventory() or object_index not in _room_cell.room_inventory):
		close_details()


func close_details() -> void:
	hide()
	object_index = -1
	_room_cell = null


func _discard_object() -> void:
	if _room_cell == null and is_instance_valid(player) and player.drop_object(object_index):
		close_details()
	else:
		_refresh_actions()


func _on_inventory_changed() -> void:
	if visible and _room_cell == null and not Game.has_object(object_index):
		close_details()
	_refresh_actions()


func _on_room_inventory_changed(_cell: Cell) -> void:
	_refresh_actions()


func _on_cell_changed(_cell: Cell) -> void:
	_refresh_actions()

