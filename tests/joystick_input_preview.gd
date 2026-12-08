class_name JoystickInputPreview
extends DungeonUi

var _walked: bool = false
var _moves: int = 0
var _turns: int = 0


func _enter_tree() -> void:
	Game.create_character("Prueba de joysticks", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.UP * 2]:
		var cell: Cell = world.level.cells[world.player.grid_position + offset]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, offset != Vector2i.UP * 2)
	world.player.cell_changed.connect(_on_arrival)
	world.player.construction_rotation_requested.connect(_on_rotation)
	world.player.construction_state_changed.connect(_trace_preview)
	_trace_rects.call_deferred()
	_drag_sequence.call_deferred()


func _drag_sequence() -> void:
	await get_tree().create_timer(0.8).timeout
	var move_stick: VirtualJoystick = get_node("%VirtualJoystickLeft") as VirtualJoystick
	var rotate_stick: VirtualJoystick = get_node("%VirtualJoystickRight") as VirtualJoystick
	await _drag_stick(move_stick, Vector2.UP * 90.0)
	await get_tree().create_timer(1.0).timeout
	await _drag_stick(rotate_stick, Vector2.RIGHT * 90.0)
	await get_tree().create_timer(0.5).timeout
	await _drag_stick(rotate_stick, Vector2.LEFT * 90.0)


func _drag_stick(stick: VirtualJoystick, offset: Vector2) -> void:
	# Real touch/drag events pass through the engine control; no action injection.
	var center: Vector2 = stick.get_global_rect().get_center()
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 0
	touch.position = center
	touch.pressed = true
	Input.parse_input_event(touch)
	await get_tree().create_timer(0.1).timeout
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = center + offset
	drag.relative = offset
	Input.parse_input_event(drag)
	for step: int in range(4):
		await get_tree().create_timer(0.2).timeout
		drag = InputEventScreenDrag.new()
		drag.index = 0
		drag.position = center + offset + offset.normalized() * float(step % 2)
		drag.relative = offset.normalized()
		Input.parse_input_event(drag)
	touch = InputEventScreenTouch.new()
	touch.index = 0
	touch.position = center + offset
	touch.pressed = false
	Input.parse_input_event(touch)


func _trace_rects() -> void:
	var move_stick: VirtualJoystick = get_node("%VirtualJoystickLeft") as VirtualJoystick
	var rotate_stick: VirtualJoystick = get_node("%VirtualJoystickRight") as VirtualJoystick
	print("LIVE_JOYSTICKS move_rect=", move_stick.get_global_rect(), " rotate_rect=", rotate_stick.get_global_rect(), " origin=", world.player.grid_position)
	move_stick.pressed.connect(func() -> void: print("LIVE_MOVE_STICK_PRESSED"))
	rotate_stick.pressed.connect(func() -> void: print("LIVE_ROTATE_STICK_PRESSED"))


func _on_arrival(cell: Cell) -> void:
	_moves += 1
	print("LIVE_JOYSTICK_MOVED count=", _moves, " cell=", cell.grid_position)
	if not _walked:
		_walked = true
		_prepare_rotation.call_deferred()


func _prepare_rotation() -> void:
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	world.level.metadata.rooms[6]["index"] = 3
	world.level.metadata.rooms[6]["content"] = RoomCatalog.RoomContent.EMPTY
	world.level.metadata.rooms[6]["count"] = 0
	world.construction.direction = Vector2i.UP
	world.construction.target = target
	world.construction.room_roll = 6
	world.construction._show_preview()
	room_hud._refresh()


func _on_rotation(turn: int) -> void:
	_turns += 1
	print("LIVE_JOYSTICK_ROTATE count=", _turns, " turn=", turn, " quarter=", world.construction.preview.quarter_rotation)


func _trace_preview() -> void:
	if is_instance_valid(world.construction.preview):
		print("LIVE_JOYSTICK_PREVIEW quarter=", world.construction.preview.quarter_rotation, " rotating=", world.construction.preview.is_rotating, " moving=", world.player.is_moving)
