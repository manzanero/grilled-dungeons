class_name DungeonIntro
extends DungeonDialog

signal continued()

var _owns_pause: bool = false
@onready var item_card: ObjectCard = %StartingItemCard
@onready var item_details: ArchetypeAbilityDetails = $ItemDetails


func _ready() -> void:
	super._ready()
	item_card.inspection_only = true
	item_card.activation_button.focus_mode = Control.FOCUS_ALL
	item_card.passive_clicked.connect(_inspect_starting_item)
	item_card.inspection_requested.connect(_inspect_index)
	confirmed.connect(_continue)


func show_level(level_id: int, starting_item: int) -> void:
	if visible:
		return
	title = "Mazmorra %d" % level_id
	item_card.visible = starting_item > ObjectCatalog.Objects.ROCK_TRAP and ObjectCatalog.object_data.has(starting_item)
	dialog_text = "Objeto inicial" if item_card.visible else "Sin objeto inicial"
	if item_card.visible:
		item_card.initialize(starting_item as ObjectCatalog.Objects)
	_owns_pause = not get_tree().paused
	if _owns_pause:
		get_tree().paused = true
	open()
	open_modal([item_card.activation_button, get_ok_button()], get_ok_button())


func _inspect_starting_item() -> void:
	_inspect_index(item_card.object_index)


func _inspect_index(index: int) -> void:
	if not visible or not item_card.visible or item_details.visible or index != item_card.object_index:
		return
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	item_details.show_ability(definition.name, definition.description, ObjectCatalog.get_texture(index))


func _continue() -> void:
	if not visible or item_details.visible:
		return
	hide()
	_release_pause()
	continued.emit()


func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _exit_tree() -> void:
	_release_pause()
