class_name NewGame
extends Control

const SESSION = preload("res://assets/data/game_session.gd")
const DUNGEONS = preload("res://assets/data/dungeon_definition.gd")
const DUNGEON_UI = preload("res://assets/ui/dungeon_ui/dungeon_ui.tscn")
const MENU_PATH: String = "res://assets/ui/main_menu/main_menu.tscn"

# Identifier of the chosen table entry (2..12); no dice are rolled.
var _roll: int = 7
var _starting: bool = false
var _buttons: Array[Button] = []

@onready var name_input: LineEdit = %CharacterName
@onready var archetype_selector: OptionButton = %Archetype
@onready var result_label: Label = %Result
@onready var status_label: Label = %Status
@onready var grid: GridContainer = %DungeonGrid
@onready var details_label: Label = %Details

func _ready() -> void:
	SESSION.character = {}
	for entry_id: int in range(2, 13):
		var entry: Dictionary = SESSION.archetype_for_roll(entry_id)
		archetype_selector.add_item(str(entry.archetype), entry_id)
	archetype_selector.select(5) # Table entry 7: Humano · Guerrero.
	archetype_selector.item_selected.connect(_on_archetype_selected)
	_on_archetype_selected(5)
	status_label.text = "Selecciona una mazmorra disponible para comenzar. El nombre es opcional."
	%Back.pressed.connect(_on_back_pressed)
	for id: int in range(1, 101):
		var button: Button = Button.new()
		button.name = "Dungeon%d" % id
		button.text = "%02d" % id
		button.custom_minimum_size = Vector2(48, 34)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 15)
		button.disabled = true
		button.mouse_entered.connect(_show_metadata.bind(id))
		button.focus_entered.connect(_show_metadata.bind(id))
		button.pressed.connect(_on_dungeon_pressed.bind(id))
		grid.add_child(button)
		_buttons.append(button)
	_update_buttons()
	_show_metadata(1)
	name_input.grab_focus()

func _on_archetype_selected(_index: int) -> void:
	_roll = archetype_selector.get_selected_id()
	var archetype: Dictionary = SESSION.archetype_for_roll(_roll)
	result_label.text = "Arquetipo: %s\nSalud: %s\nHabilidad: %s" % [archetype.archetype, archetype.health, archetype.ability]

func _selected_character() -> Dictionary:
	var character_name: String = name_input.text.strip_edges()
	if character_name.is_empty():
		character_name = "Héroe Anónimo"
	return SESSION.create_character(character_name, _roll)

func _map_exists(id: int) -> bool:
	return FileAccess.file_exists("res://resources/dungeons/%d.txt" % id)

func _is_available(id: int) -> bool:
	return SESSION.unlocked_dungeons.has(id) and _map_exists(id)

func _availability_text(id: int) -> String:
	var reasons: PackedStringArray = []
	if not SESSION.unlocked_dungeons.has(id):
		reasons.append("Bloqueada")
	if not _map_exists(id):
		reasons.append("Sin mapa")
	if not reasons.is_empty():
		return " · ".join(reasons)
	return "Disponible"

func _update_buttons() -> void:
	for index: int in range(_buttons.size()):
		var id: int = index + 1
		_buttons[index].disabled = not _is_available(id) or _starting
		_buttons[index].tooltip_text = "Mazmorra %d · %s" % [id, _availability_text(id)]

func _show_metadata(id: int) -> void:
	var metadata: Dictionary = {}
	if _map_exists(id):
		metadata = DUNGEONS.load_dungeon(id)
	details_label.text = "MAZMORRA %02d\n%s\n\nTema: %s\nObjeto inicial: %s" % [id, _availability_text(id), str(metadata.get("theme_name", "")), str(metadata.get("starting_item", "")) if not str(metadata.get("starting_item", "")).is_empty() else "Pendiente"]

func _on_dungeon_pressed(id: int) -> void:
	if _starting or not _is_available(id):
		return
	_starting = true
	SESSION.character = _selected_character()
	SESSION.dungeon_id = id
	_update_buttons()
	status_label.text = "Cargando mazmorra %d…" % id
	_enter_world.call_deferred()

func _enter_world() -> void:
	var error: Error = get_tree().change_scene_to_packed(DUNGEON_UI)
	if error != OK:
		_starting = false
		SESSION.character = {}
		_update_buttons()
		status_label.text = "No se pudo cargar la mazmorra. Inténtalo de nuevo."
		push_error("No se pudo abrir World: %s" % error_string(error))

func _on_back_pressed() -> void:
	if _starting:
		return
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error != OK:
		status_label.text = "No se pudo volver al menú."
