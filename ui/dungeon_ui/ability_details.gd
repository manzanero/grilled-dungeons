class_name ArchetypeAbilityDetails
extends DungeonModal

@onready var archetype_name: Label = $Layer/Shade/Center/Frame/Panel/Margin/Content/ObjectName
@onready var portrait: TextureRect = $Layer/Shade/Center/Frame/Panel/Margin/Content/ObjectIcon
@onready var description: Label = $Layer/Shade/Center/Frame/Panel/Margin/Content/Description
@onready var close_button: Button = $Layer/Shade/Center/Frame/Panel/Margin/Content/Buttons/CloseButton


func _ready() -> void:
	super._ready()
	($Layer/Shade/Center/Frame/Panel/Margin/Content/Buttons/DiscardButton as Button).hide()
	dismiss_requested.connect(close_details)
	close_button.pressed.connect(close_details)


func show_ability(character_name: String, ability: String, texture: Texture2D) -> void:
	archetype_name.text = character_name
	portrait.texture = texture
	description.text = ability
	open_modal([close_button], close_button)


func close_details() -> void:
	hide()

