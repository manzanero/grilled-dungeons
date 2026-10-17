class_name World
extends Node3D

signal game_started(game_data)
signal monsters_updated(monsters_data)

const LEVEL_SCENE: PackedScene = preload("res://assets/level/level.tscn")
const PLAYER_SCENE: PackedScene = preload("res://assets/player/player.tscn")
const SESSION = preload("res://data/game_session.gd")
const DEFINITION = preload("res://data/dungeon_definition.gd")
const CONSTRUCTION = preload("res://assets/world/dungeon_construction.gd")

var construction: DungeonConstruction
var player: Player
var level: Level
var hud: CanvasLayer

@onready var levels_parent: Node3D = $Levels
@onready var camera: Camera = %Camera

func _ready() -> void:
	level = LEVEL_SCENE.instantiate() as Level
	levels_parent.add_child(level)
	level.initialize(SESSION.dungeon_id)
		
	camera.level = level
	camera.distance = 22.0
	
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.cell_changed.connect(camera.follow_cell)
	player.initialize(level, level.start_position)
	
	construction = CONSTRUCTION.new()
	add_child(construction)
	construction.initialize(player, level)
	
	SESSION.character.has_ring = false
	var starting_item: String = str(level.metadata.get("starting_item", ""))
	if not starting_item.is_empty():
		SESSION.add_item(starting_item)
	
	game_started.emit(level.metadata)
