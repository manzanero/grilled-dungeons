class_name World
extends Node3D

const LEVEL_SCENE: PackedScene = preload("res://assets/level/level.tscn")
const PLAYER_SCENE: PackedScene = preload("res://assets/player/player.tscn")
const SESSION = preload("res://assets/data/game_session.gd")
const DEFINITION = preload("res://assets/data/dungeon_definition.gd")
const HUD = preload("res://assets/ui/dungeon_hud.gd")
const CONSTRUCTION = preload("res://assets/world/dungeon_construction.gd")

signal control_message_changed(message: String)
var construction: DungeonConstruction

var player: Player
var current_level: Level
var hud: CanvasLayer

@onready var levels_parent: Node3D = $Levels
@onready var camera: Camera = %Camera

func _ready() -> void:
	if SESSION.character.is_empty():
		get_tree().change_scene_to_file.call_deferred("res://assets/ui/new_game/new_game.tscn")
		return
	current_level = LEVEL_SCENE.instantiate() as Level
	levels_parent.add_child(current_level)
	if not current_level.initialize(SESSION.dungeon_id):
		get_tree().change_scene_to_file.call_deferred("res://assets/ui/new_game/new_game.tscn")
		return
	camera.level = current_level
	camera.distance = 22.0
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.cell_changed.connect(camera.follow_cell)
	player.initialize(current_level, current_level.start_position)
	construction = CONSTRUCTION.new()
	add_child(construction)
	construction.initialize(player, current_level)
	construction.message_changed.connect(_on_control_message)
	construction.cell_built.connect(_on_cell_built)
	SESSION.character.has_ring = false
	var starting_item: String = str(current_level.metadata.get("starting_item", ""))
	if not starting_item.is_empty():
		SESSION.add_item(starting_item)
		
	hud = HUD.new()
	add_child(hud)
	hud.initialize(self)
	hud.add_log("Entrando en la mazmorra %d." % SESSION.dungeon_id)

func reveal_adjacent(direction: Vector2i, quarter_turn: int) -> void:
	# Legacy HUD reveal controls now enter preview mode, never commit directly.
	if not is_instance_valid(construction):
		return
	construction.begin(direction)
	if player.is_building:
		for turn: int in range(posmod(quarter_turn, 4)):
			construction.rotate_preview()

func _on_control_message(message: String) -> void:
	control_message_changed.emit(message)
	if is_instance_valid(hud):
		hud.add_log(message)

func _on_cell_built(_cell: Cell) -> void:
	if is_instance_valid(hud):
		hud.refresh()

func _table_ready(table: Dictionary, room_table: bool) -> bool:
	for roll: int in range(2, 13):
		var entry: Dictionary = table.get(roll, {})
		if str(entry.get("name", "")).is_empty() or int(entry.get("max", -1)) < 0:
			return false
		if room_table and (int(entry.get("mesh", -1)) < 0):
			return false
	return true
