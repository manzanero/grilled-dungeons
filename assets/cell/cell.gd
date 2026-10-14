class_name Cell
extends Node3D


var index: int = 0:
	set(value):
		index = value
		room = RoomCatalog.get_by_index(index)
		_queue_floor_update()

var grid_position: Vector2i
var quarter_rotation: int = 0:
	set(value):
		quarter_rotation = value
		_queue_floor_update()

var is_revealed: bool = true:
	set(value):
		is_revealed = value
		_queue_floor_update()
		
var theme: int = 0
var is_exit: bool = false
var is_start: bool = false
var has_ring: bool = false
var is_cavern: bool = false

var monster: MonsterCatalog.MonsterDefinition
var room: RoomCatalog.RoomDefinition
var _update_pending: bool = false

@onready var mesh_instance: MeshInstance3D = %MeshInstance


func _ready() -> void:
	_queue_floor_update()
	

func initialize(new_index: int, new_quarter_rotation: int, revealed: bool = true, new_theme: int = 0) -> void:
	is_revealed = revealed
	theme = new_theme
	index = new_index
	quarter_rotation = new_quarter_rotation
	

func get_openned_ways() -> Array:
	return room.get_openned_ways(quarter_rotation)
	

func _queue_floor_update() -> void:
	if _update_pending:
		return
		
	_update_pending = true
	_update.call_deferred()


func _update() -> void:
	_update_pending = false
	if not is_revealed:
		mesh_instance.mesh = null
		return
		
	var cell_mesh: Mesh = load(room.mesh_path) as Mesh
	mesh_instance.mesh = cell_mesh
	mesh_instance.position = Vector3(0, -1, 0)
	mesh_instance.rotation.y = quarter_rotation * deg_to_rad(-90)
