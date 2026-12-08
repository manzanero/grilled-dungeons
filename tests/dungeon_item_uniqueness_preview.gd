class_name DungeonItemUniquenessPreview
extends DungeonUi

var requests: int = 0
var _target: Cell
var _initially_present: Array[int] = []


func _enter_tree() -> void:
	Game.create_character("Prueba de sucesor básico", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	var origin: Cell = world.player.current_cell
	origin.is_exit = false
	origin.has_ring = false
	origin.monster = null
	origin.initialize(4, 0, true)
	_target = world.level.cells[world.player.grid_position + Vector2i.UP * 2]
	_target.is_exit = false
	_target.has_ring = false
	_target.monster = null
	_target.initialize(4, 0, true)
	_target.treasures_remaining = 1
	var remote_cells: Array[Cell] = []
	for cell: Cell in world.level.cells.values():
		if cell != origin and cell != _target:
			cell.room_inventory.clear()
			cell.is_revealed = false
			remote_cells.append(cell)
	# All ordinary basic items except Ice Staff already exist in hidden rooms.
	# A real physical roll of any duplicate must reach Ice Staff without rerolling.
	var cursor: int = 0
	for object_id: int in ObjectCatalog.get_basic_object_indices():
		if object_id in [ObjectCatalog.Objects.ROCK_TRAP, ObjectCatalog.Objects.ICE_STAFF]:
			continue
		_initially_present.append(object_id)
		if not Game.has_object(object_id):
			remote_cells[floori(float(cursor) / float(Cell.INVENTORY_CAPACITY))].room_inventory.append(object_id)
			cursor += 1
	var button: Button = Button.new()
	button.name = "OpenUniquenessChestButton"
	button.text = "Abrir botín de prueba"
	button.position = Vector2(500, 20)
	button.size = Vector2(240, 40)
	add_child(button)
	button.pressed.connect(_open_test_loot)
	player_dice_tray.roll_timeout = 2.0
	player_dice_tray.hold_seconds = 0.15
	player_dice_tray.roll_started.connect(_on_roll_started)
	player_dice_tray.result_ready.connect(_on_result)
	room_hud._refresh()
	print("LIVE_UNIQUENESS_READY hidden_items=", cursor)


func _open_test_loot() -> void:
	world.selection.select_cell(_target.grid_position)
	world.player.open_ranged_treasures(_target)


func _on_roll_started() -> void:
	requests += 1
	print("LIVE_UNIQUENESS_REQUEST count=", requests)


func _on_result(values: Array[int]) -> void:
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_vector(Vector2i(values[0], values[1]))
	print("LIVE_UNIQUENESS_RESULT physical=", values, " duplicate_was_present=", int(definition.object) in _initially_present, " requests=", requests, " pending=", world.player.chest_roll_pending, " remote_objects=", _target.room_inventory, " local_objects=", world.player.current_cell.room_inventory, " message=", world.player.environment_message)
