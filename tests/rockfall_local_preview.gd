class_name RockfallLocalPreview
extends DungeonUi

var _original_matrix: Dictionary = {}
var _chest: Cell
var _click_target: Control


func _enter_tree() -> void:
	Game.create_character("Prueba de derrumbe", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	# Test fixture only: every treasure entry triggers rocks. Dice remain physical.
	_original_matrix = ObjectCatalog.object_matrix.duplicate()
	for index: int in ObjectCatalog.object_data:
		ObjectCatalog.get_texture(index)
	for coordinate: Vector2i in ObjectCatalog.object_matrix:
		ObjectCatalog.object_matrix[coordinate] = ObjectCatalog.Objects.ROCK_TRAP


func _ready() -> void:
	super._ready()
	var origin: Cell = world.player.current_cell
	var direction: Vector2i = Vector2i.UP if world.player.grid_position.y > 0 else Vector2i.DOWN
	for step: int in range(2):
		var cell: Cell = world.level.cells[world.player.grid_position + direction * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	_chest = world.level.cells[world.player.grid_position + direction]
	_chest.room_content = RoomCatalog.RoomContent.TREASSURE
	_chest.room_roll = 10
	world.level.metadata.rooms[10].used = 1
	world.player._visited_cells.clear()
	world.player._visited_cells.append(origin)
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	player_dice_tray.result_ready.connect(_trace)
	world.camera._focus = origin.global_position + world.camera.focus_offset
	world.camera._update_camera()
	room_hud._refresh()
	_click_target = Control.new()
	_click_target.name = "RockfallCellClick"
	_click_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_click_target.size = Vector2(8, 8)
	add_child(_click_target)
	print("ROCKFALL_CHEST_BUTTON=", room_hud.chest_open_button.get_path())


func _process(_delta: float) -> void:
	if is_instance_valid(_click_target):
		var point: Vector2 = world.camera.camera.unproject_position(_chest.global_position)
		_click_target.global_position = render_surface.get_global_transform_with_canvas() * point - Vector2(4, 4)


func _trace(values: Array[int]) -> void:
	print("ROCKFALL_LOCAL dice=", values, " health=", world.player.combat.health, " hero=", world.player.grid_position, " moving=", world.player.is_moving, " collapsed=", _chest.is_rockfall, " type=", _chest.index, " damage_pending=", world.player.trap_roll_pending, " items=", _chest.room_inventory)


func _exit_tree() -> void:
	ObjectCatalog.object_matrix = _original_matrix
