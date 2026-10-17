class_name Player
extends Node3D

signal cell_changed(cell: Cell)
signal ring_collected(cell: Cell)
signal exit_locked(cell: Cell)
signal construction_requested(direction: Vector2i)
signal construction_rotate_requested()
signal construction_confirm_requested()

var is_building: bool = false

var has_ring: bool = false

var level: Level
var current_cell: Cell
var grid_position: Vector2i = Vector2i.ZERO

@export var walk_speed: float = 5.0

var is_moving: bool = false
var direction: Vector2i = Vector2i.ZERO
var _destination: Vector2i = Vector2i.ZERO
var _destination_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	pass


func initialize(new_level: Level, start_position: Vector2i = Vector2i.ZERO) -> void:
	has_ring = false
	is_moving = false
	is_building = false
	level = new_level
	grid_position = start_position
	current_cell = level.cells[grid_position]
	level.current_cell = current_cell
	global_position = current_cell.global_position
	_destination = grid_position
	_destination_position = global_position
	cell_changed.emit(current_cell)


func _process(delta: float) -> void:
	if not is_moving:
		return
		
	global_position = global_position.move_toward(_destination_position, maxf(walk_speed, 0.1) * delta)
	if global_position.is_equal_approx(_destination_position):
		global_position = _destination_position
		grid_position = _destination
		current_cell = level.cells[grid_position]
		level.current_cell = current_cell
		is_moving = false
		_collect_ring()
		cell_changed.emit(current_cell)


func _collect_ring() -> void:
	if current_cell.has_ring:
		current_cell.has_ring = false
		has_ring = true
		ring_collected.emit(current_cell)

	
func _is_valid_move(cell: Cell, new_direction: Vector2i) -> bool:
	var opened_ways := cell.get_openned_ways()
	var quarter_rotation := Utils.dir_to_int(new_direction)
	return opened_ways[quarter_rotation]


func move_to_adjacent(new_direction: Vector2i) -> bool:
	if is_moving:
		return false
		
	if absi(new_direction.x) + absi(new_direction.y) != 1:
		return false
	
	var destination: Vector2i = grid_position + direction
	var cell: Cell = level.cells.get(grid_position)
	var destination_cell: Cell = level.cells.get(destination)
	if not destination_cell:
		return false
	
	if not _is_valid_move(cell, direction):
		return false
	
	if not _is_valid_move(destination_cell, -direction):
		return false
		
	if not destination_cell.is_revealed:
		if is_building:
			construction_confirm_requested.emit()
		else:
			construction_requested.emit(direction)
			return false
		
	if destination_cell.is_exit and not has_ring:
		exit_locked.emit(destination_cell)
		return false
		
	_destination = destination
	_destination_position = destination_cell.global_position
	is_moving = true
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	
	direction = Vector2i.ZERO
	if event.is_action_pressed("move_north"):
		direction = Vector2i(0, -1)
	elif event.is_action_pressed("move_south"):
		direction = Vector2i(0, 1)
	elif event.is_action_pressed("move_west"):
		direction = Vector2i(-1, 0)
	elif event.is_action_pressed("move_east"):
		direction = Vector2i(1, 0)
		
	if is_building:
		if event.is_action_pressed("build_rotate"):
			construction_rotate_requested.emit()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("build_confirm") or direction != Vector2i.ZERO:
			construction_confirm_requested.emit()
			get_viewport().set_input_as_handled()
		
	if direction != Vector2i.ZERO:
		move_to_adjacent(direction)
		get_viewport().set_input_as_handled()
