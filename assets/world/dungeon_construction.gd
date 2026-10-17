class_name DungeonConstruction
extends Node3D

signal message_changed(message: String)
signal cell_built(cell: Cell)

const DEFINITION = preload("res://data/dungeon_definition.gd")
const CELL_SCENE: PackedScene = preload("res://assets/cell/cell.tscn")
const HIGHLIGHT: Shader = preload("res://assets/cell/construction_highlight.gdshader")

var player: Player
var level: Level
var direction: Vector2i
var target: Cell
var preview: Cell
var room_roll: int = -1
var quarter_turn: int = 0

func initialize(new_player: Player, new_level: Level) -> void:
	player = new_player
	level = new_level
	player.construction_requested.connect(begin)
	player.construction_rotate_requested.connect(rotate_preview)
	player.construction_confirm_requested.connect(confirm)

#func usable_rooms() -> Dictionary:
#	var result: Dictionary = {}
#	var rooms: Dictionary = level.metadata.rooms
#	for roll: int in range(2, 13):
#		var room_definitinon: Dictionary = rooms[roll]
#		if DEFINITION.available(rooms[roll]):
#			result[roll] = room_definitinon
#	return result

func begin(new_direction: Vector2i) -> void:
	direction = new_direction
	if player.is_moving or player.is_building or absi(direction.x) + absi(direction.y) != 1:
		return
		
	var coordinates: Vector2i = player.grid_position + direction
	if not level.cells.has(coordinates):
		return
		
	var cell: Cell = level.cells[coordinates]
	if cell.is_revealed:
		return
		
	var rooms: Dictionary = level.metadata.rooms  #usable_rooms()
	room_roll = DEFINITION.get_roll(rooms)
	target = cell
	player.is_building = true
	preview = CELL_SCENE.instantiate() as Cell
	
	var room: Dictionary = rooms[room_roll]
	preview.initialize(room.index, quarter_turn, true, level.metadata.theme)
	add_child(preview)
	preview.global_position = target.global_position
	
	while not preview.get_openned_ways()[Utils.dir_to_int(-direction)]:
		preview.quarter_rotation = posmod(preview.quarter_rotation + 1, 4)
	
	var overlay: ShaderMaterial = ShaderMaterial.new()
	overlay.shader = HIGHLIGHT
	preview.mesh_instance.material_overlay = overlay
	_update_message()

func rotate_preview() -> void:
	if not player.is_building or not is_instance_valid(preview):
		return
		
	preview.quarter_rotation = posmod(preview.quarter_rotation + 1, 4)
	while not preview.get_openned_ways()[Utils.dir_to_int(-direction)]:
		preview.quarter_rotation = posmod(preview.quarter_rotation + 1, 4)
		
	_update_message()
	
func confirm() -> void:
	var room: Dictionary = level.metadata.rooms[room_roll]
	room.used = room.get("used", 0) + 1
	target.initialize(preview.index, preview.quarter_rotation, true, level.metadata.theme)
	
	if room.content == RoomCatalog.RoomContent.MONSTER:
		var monsters: Dictionary = level.metadata.monsters
		var monster_roll: int = DEFINITION.get_roll(monsters)
		var monster: Dictionary = monsters[monster_roll]
		monster.used = monster.get("used", 0) + 1
		target.monster = MonsterCatalog.get_by_index(monster.index)
		
	preview.queue_free()
	preview = null
	target = null
	player.is_building = false
	
	message_changed.emit("Casilla construida. WASD para moverte; permaneces en tu casilla actual.")
	cell_built.emit(target)

func _update_message() -> void:
	var rooms: Dictionary = level.metadata.get("rooms", {})
	var entry: Dictionary = rooms.get(room_roll, {})
	message_changed.emit("Construcción: %s · %d° · R: girar · E: construir (sin moverte)." % [str(entry.get("name", "")), quarter_turn * 90])
