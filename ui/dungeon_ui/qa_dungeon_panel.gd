class_name QaDungeonPanel
extends DungeonModal

signal closed()

var _combat: CombatEncounter
var _player_tray: DiceTray
var _monster_tray: DiceTray

@onready var _filter: LineEdit = %ItemFilter
@onready var _items: OptionButton = %ItemList
@onready var _add: Button = %AddItem
@onready var _immortal: CheckButton = %Immortal
@onready var _player_faces: LineEdit = %PlayerFaces
@onready var _monster_faces: LineEdit = %MonsterFaces
@onready var _status: Label = %Status
@onready var _close_button: Button = %Close


func _ready() -> void:
	super._ready()
	_filter.text_changed.connect(_refresh_items)
	_add.pressed.connect(_add_item)
	_immortal.toggled.connect(_set_immortal)
	(%RestoreHealth as Button).pressed.connect(_restore_health)
	(%HealthPlus as Button).pressed.connect(_adjust_health.bind(1))
	(%HealthMinus as Button).pressed.connect(_adjust_health.bind(-1))
	(%ApplyFaces as Button).pressed.connect(_apply_queues)
	(%ClearFaces as Button).pressed.connect(_clear_queues)
	_close_button.pressed.connect(_close)


func bind_game(combat: CombatEncounter, player_tray: DiceTray, monster_tray: DiceTray) -> void:
	_combat = combat
	_player_tray = player_tray
	_monster_tray = monster_tray


func open_panel() -> bool:
	if not Game.qa_tools_enabled() or not is_instance_valid(_combat) or not get_tree().paused:
		return false
	_immortal.set_pressed_no_signal(_combat.qa_immortal)
	_player_faces.text = _format_queue(_player_tray.qa_faces)
	_monster_faces.text = _format_queue(_monster_tray.qa_faces)
	_status.text = ""
	_refresh_items(_filter.text)
	open_modal([_close_button], _close_button)
	return true


func _input(event: InputEvent) -> void:
	if _is_covered_by_modal():
		return
	# The game is paused and Pausa is hidden; leave text entry and normal
	# keyboard focus navigation to Godot instead of the modal's button loop.
	if event.is_action_pressed("ui_cancel", false):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _refresh_items(filter_text: String) -> void:
	_items.clear()
	var ids: Array[int] = []
	ids.assign(ObjectCatalog.object_data.keys())
	ids.sort_custom(func(a: int, b: int) -> bool:
		return ObjectCatalog.get_object_by_index(a).name.nocasecmp_to(ObjectCatalog.get_object_by_index(b).name) < 0)
	var query: String = filter_text.strip_edges().to_lower()
	for id: int in ids:
		if id in [ObjectCatalog.Objects.ROCK_TRAP, ObjectCatalog.Objects.RING]:
			continue
		var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(id)
		if query.is_empty() or definition.name.to_lower().contains(query):
			_items.add_item(definition.name, id)
	_add.disabled = _items.item_count == 0
	if not _add.disabled:
		_items.select(0)


func _add_item() -> void:
	if not Game.qa_tools_enabled() or not visible or _items.selected < 0:
		return
	var id: int = _items.get_selected_id()
	if Game.has_object(id):
		_status.text = "Ya tienes ese objeto."
	elif id != ObjectCatalog.Objects.LOYAL_BEAR and Game.character.inventory.size() >= Game.INVENTORY_CAPACITY:
		_status.text = "El inventario está lleno."
	elif Game.add_object(id):
		_status.text = "Añadido: %s." % ObjectCatalog.get_object_by_index(id).name


func _set_immortal(enabled: bool) -> void:
	if Game.qa_tools_enabled() and visible:
		_combat.qa_immortal = enabled


func _restore_health() -> void:
	_change_health(int(Game.character.max_health))


func _adjust_health(delta: int) -> void:
	_change_health(_combat.health + delta)


func _change_health(value: int) -> void:
	if not Game.qa_tools_enabled() or not visible or not get_tree().paused:
		return
	_combat.qa_set_health(value)
	_status.text = "Vida: %d / %d" % [_combat.health, int(Game.character.max_health)]


static func parse_faces(input: String) -> Array[int]:
	var faces: Array[int] = []
	for digit: String in input:
		if digit in [",", ";", " ", "\t", "\n", "\r"]:
			continue
		if digit not in ["1", "2", "3", "4", "5", "6"]:
			return [-1]
		faces.append(digit.to_int())
	return faces


func _apply_queues() -> void:
	if not Game.qa_tools_enabled() or not visible:
		return
	var player_faces: Array[int] = parse_faces(_player_faces.text)
	var monster_faces: Array[int] = parse_faces(_monster_faces.text)
	if player_faces.has(-1) or monster_faces.has(-1):
		_status.text = "Usa caras del 1 al 6, seguidas o separadas por comas o espacios."
		return
	_set_queues(player_faces, monster_faces)


func _clear_queues() -> void:
	if Game.qa_tools_enabled() and visible and _set_queues([], []):
		_player_faces.clear()
		_monster_faces.clear()


func _set_queues(player_faces: Array[int], monster_faces: Array[int]) -> bool:
	if (_player_tray.state == DiceTray.State.ROLLING and player_faces != _player_tray.qa_faces) or (_monster_tray.state == DiceTray.State.ROLLING and monster_faces != _monster_tray.qa_faces):
		_status.text = "Hay una tirada en curso. Termínala antes de cambiar su cola."
		return false
	_player_tray.qa_faces = player_faces
	_monster_tray.qa_faces = monster_faces
	_status.text = "Colas guardadas: %d del jugador, %d del monstruo." % [player_faces.size(), monster_faces.size()]
	return true


static func _format_queue(faces: Array[int]) -> String:
	var tokens: PackedStringArray = []
	for face: int in faces:
		tokens.append(str(face))
	return ", ".join(tokens)
