class_name Level
extends Node3D

const CELL_SCENE: PackedScene = preload("res://assets/cell/cell.tscn")
const GRID_SIZE: int = 10
const CELL_SIZE: float = 5.0

@export var dungeon_id: int = 1

var cells: Dictionary[Vector2i, Cell] = {}
var current_cell: Cell
var start_position: Vector2i = Vector2i(-1, -1)
var exit_position: Vector2i = Vector2i(-1, -1)
var _map_rows: Array[PackedStringArray] = []
var metadata: Dictionary = {}
const DEFINITION = preload("res://assets/data/dungeon_definition.gd")

@onready var cells_parent: Node3D = $Cells


func _ready() -> void:
	pass


func initialize(new_dungeon_id: int = 1) -> bool:
	var path: String = "res://resources/dungeons/%d.txt" % new_dungeon_id
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("No se pudo abrir el mapa: %s" % path)
		return false
		
	metadata = DEFINITION.load_dungeon(new_dungeon_id)
	
	var lines: PackedStringArray = metadata.grid.split("\n", true)
	
	# Solo elimina el salto final; conserva las filas vacías de la rejilla.
	if lines.size() == GRID_SIZE + 1 and lines[-1].is_empty():
		lines.remove_at(lines.size() - 1)
		
	var parsed_rows: Array[PackedStringArray] = []
	var parsed_start: Vector2i = Vector2i(-1, -1)
	var parsed_exit: Vector2i = Vector2i(-1, -1)
	for z: int in range(GRID_SIZE):
		var fields: PackedStringArray = lines[z].split("\t", true)
		if fields.size() != GRID_SIZE:
			push_error("La fila %d debe contener 10 campos separados por tabuladores." % (z + 1))
			return false
			
		parsed_rows.append(fields)
		for x: int in range(GRID_SIZE):
			if fields[x] == "I":
				parsed_start = Vector2i(x, z)
			elif fields[x] == "E":
				parsed_exit = Vector2i(x, z)
				
	dungeon_id = new_dungeon_id
	_map_rows = parsed_rows
	start_position = parsed_start
	exit_position = parsed_exit
	
	# build_grid
	cells.clear()
	for z: int in range(GRID_SIZE):
		for x: int in range(GRID_SIZE):
			var symbol: String = _map_rows[z][x]
			var coordinates: Vector2i = Vector2i(x, z)
			var cell_type: int = _type_for_symbol(symbol, coordinates)
			var cell: Cell = CELL_SCENE.instantiate() as Cell
			cell.name = "Cell_%d_%d" % [x, z]
			cell.position = Vector3(x * CELL_SIZE, 0.0, z * CELL_SIZE)
			cell.is_start = symbol == "I"
			cell.is_exit = symbol == "E"
			cell.has_ring = symbol == "R"
			cell.is_cavern = symbol == "C"
			cell.initialize(cell_type, 0, cell_type > 0 or cell.is_cavern, metadata.theme)
			cells[coordinates] = cell
			cells_parent.add_child(cell)
			
	current_cell = cells[start_position]
	return true


func _type_for_symbol(symbol: String, coordinates: Vector2i) -> int:
	match symbol:
		"":
			return 0
		"x", "X":
			return 5
		"E", "I", "R":
			return 4
		"C":
			return 0
		"0", "1", "2", "3", "4":
			return int(symbol)
		_:
			push_warning("Símbolo '%s' sin definir en %s: casilla sin malla." % [symbol, coordinates])
			return -1
