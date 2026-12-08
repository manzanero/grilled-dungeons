class_name NewGame
extends Control

const SESSION = preload("res://data/game_session.gd")
const DUNGEON_UI = preload("res://ui/dungeon_ui/dungeon_ui.tscn")
const MENU_PATH: String = "res://ui/main_menu/main_menu.tscn"

const DEFAULT_ARCHETYPE = 5

var _starting: bool = false
var selected_archetype: int = DEFAULT_ARCHETYPE
var _portrait_buttons: Array[Button] = []
var _keyboard_shift: float = 0.0
var _margin_top: float
var _margin_bottom: float
var _resting_viewport_height: float
var _resting_window_height: int

@onready var _margin: MarginContainer = $Margin

@onready var name_input: LineEdit = %CharacterName
@onready var portraits: HBoxContainer = %Portraits
@onready var archetype_title: Label = %ArchetypeTitle
@onready var ability_title: Label = %AbilityTitle
@onready var tutorial_check: BaseButton = %Tutorial
@onready var difficulty_selector: OptionButton = %Difficulty
@onready var result_label: Label = %Result
@onready var status_label: Label = %Status
@onready var start_button: Button = %StartCampaign


func _ready() -> void:
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	music.play_menu()
	SESSION.character = {}
	for index: int in range(3):
		difficulty_selector.add_item("%s · Fuerza +%d" % [
			SESSION.DIFFICULTY_NAMES[index], SESSION.STRENGTH_BONUSES[index]], index)
	
	difficulty_selector.select(clampi(SESSION.difficulty, 0, 2))
	difficulty_selector.item_selected.connect(_on_difficulty_selected)
	_bind_portraits()
	tutorial_check.button_pressed = not PlayerPreferences.guide_seen()
	select_archetype(DEFAULT_ARCHETYPE)
	%Back.pressed.connect(_on_back_pressed)
	start_button.pressed.connect(_start_campaign)
	_portrait_buttons[DEFAULT_ARCHETYPE].grab_focus()
	_margin_top = _margin.offset_top
	_margin_bottom = _margin.offset_bottom
	_resting_viewport_height = get_viewport_rect().size.y
	_resting_window_height = get_window().size.y
	set_process(OS.has_feature("android") or OS.has_feature("web"))


func _process(_delta: float) -> void:
	var visible_height: float = get_viewport_rect().size.y
	if not name_input.is_editing():
		_keep_name_above_keyboard(-1.0)
		_resting_viewport_height = visible_height
		_resting_window_height = get_window().size.y
		return
	if OS.has_feature("android"):
		var keyboard_pixels: int = DisplayServer.virtual_keyboard_get_height()
		if keyboard_pixels > 0:
			var scale_y: float = absf(get_viewport().get_stretch_transform().y.y)
			# If Android already resized the game, don't subtract the keyboard twice.
			var resized_pixels: int = maxi(0, _resting_window_height - get_window().size.y)
			var covered_pixels: int = maxi(0, keyboard_pixels - resized_pixels)
			_keep_name_above_keyboard(maxf(0.0, visible_height - covered_pixels / maxf(scale_y, 0.001)))
		else:
			_keep_name_above_keyboard(-1.0)
	elif OS.has_feature("web"):
		var visible_fraction: Variant = JavaScriptBridge.eval("""(() => {
			const viewport = window.visualViewport;
			const canvas = document.querySelector('canvas');
			if (!viewport || !canvas || !matchMedia('(any-pointer: coarse)').matches || Math.abs(viewport.scale - 1) > 0.05) return -1;
			const rect = canvas.getBoundingClientRect();
			return rect.height > 0 ? (viewport.offsetTop + viewport.height - rect.top) / rect.height : -1;
		})()""")
		var keyboard_top: float = -1.0
		if (visible_fraction is float or visible_fraction is int) and visible_fraction >= 0.0 and visible_fraction < 1.0:
			keyboard_top = visible_height * visible_fraction
		elif visible_height < _resting_viewport_height - 40.0:
			keyboard_top = visible_height
		_keep_name_above_keyboard(keyboard_top)


func _keep_name_above_keyboard(keyboard_top: float) -> void:
	var shift: float = 0.0
	if keyboard_top >= 0.0:
		var field: Rect2 = name_input.get_global_rect()
		var unshifted_bottom: float = field.end.y + _keyboard_shift
		shift = clampf(unshifted_bottom + 12.0 - keyboard_top, 0.0, maxf(0.0, field.position.y + _keyboard_shift - 8.0))
	if is_equal_approx(shift, _keyboard_shift):
		return
	_keyboard_shift = shift
	_margin.offset_top = _margin_top - shift
	_margin.offset_bottom = _margin_bottom - shift


func _bind_portraits() -> void:
	var selection: ButtonGroup = ButtonGroup.new()
	for index: int in range(Game.ARCHETYPES.size()):
		var card: Node = portraits.get_child(index)
		var button: Button = card.get_node("ActivationButton") as Button
		var portrait: TextureRect = card.get_node("CharacterTextureRect") as TextureRect
		# The scene uses the gnome texture as a placeholder on duplicated cards.
		if portrait.texture == null or portrait.texture == PlayerHud.CHARACTER_TEXTURES[0]:
			portrait.texture = PlayerHud.CHARACTER_TEXTURES[index]
		var archetype: Dictionary = Game.get_archetype_data(index)
		var health_label: Label = card.get_node("HeartTextureRect/HealthLabel") as Label
		health_label.text = str(archetype.max_health)
		button.tooltip_text = archetype.archetype_name
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.button_group = selection
		button.pressed.connect(select_archetype.bind(index))
		_portrait_buttons.append(button)


func select_archetype(index: int) -> void:
	if _starting or index < 0 or index >= _portrait_buttons.size():
		return
	selected_archetype = index
	_portrait_buttons[index].set_pressed_no_signal(true)
	var archetype: Dictionary = Game.get_archetype_data(index)
	archetype_title.text = archetype.archetype_name
	ability_title.text = archetype.ability_name
	result_label.text = archetype.ability


func _on_difficulty_selected(_index: int) -> void:
	SESSION.difficulty = difficulty_selector.get_selected_id()


func _start_campaign() -> void:
	if _starting:
		return
	if not SESSION.select_dungeon(1):
		status_label.text = "No hay un mapa para el nivel 1."
		status_label.show()
		return
	_starting = true
	var character_name: String = name_input.text.strip_edges()
	if character_name.is_empty():
		character_name = "Héroe Anónimo"
	Game.create_character(character_name, selected_archetype, difficulty_selector.get_selected_id())
	start_button.disabled = true
	status_label.text = "Cargando nivel 1…"
	status_label.show()
	Game.show_first_game_guide = tutorial_check.button_pressed
	_enter_world.call_deferred()


func _enter_world() -> void:
	var error: Error = get_tree().change_scene_to_packed(DUNGEON_UI)
	if error != OK:
		_starting = false
		Game.character = {}
		Game.show_first_game_guide = false
		
		start_button.disabled = false
		status_label.text = "No se pudo cargar la mazmorra. Inténtalo de nuevo."
		push_error("No se pudo abrir World: %s" % error_string(error))


func _on_back_pressed() -> void:
	if _starting:
		return
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error != OK:
		status_label.text = "No se pudo volver al menú."
