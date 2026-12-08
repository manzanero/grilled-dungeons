class_name CellSelection
extends Node3D

signal changed(cell: Cell)

var player: Player
var level: Level
var camera: Camera
var dice_trays: Array[DiceTray] = []
var _selected_cell: Cell
var _retained_action_cell: Cell
var _marker: Node3D

# Future ranged actions can use this target without changing the player's room.
var selected_cell: Cell:
	get:
		return _selected_cell if is_instance_valid(_selected_cell) and (can_select() or _can_retain_action()) else null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_marker = Node3D.new()
	_marker.name = "SelectionBorder"
	add_child(_marker)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.8, 0.22)
	material.no_depth_test = true
	var edge: float = Level.CELL_SIZE * 0.48
	for side: int in range(4):
		var bar: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(Level.CELL_SIZE * 0.98, 0.04, 0.10) if side < 2 else Vector3(0.10, 0.04, Level.CELL_SIZE * 0.98)
		bar.mesh = box
		bar.material_override = material
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.position = Vector3(0.0, 0.05, edge if side == 0 else -edge) if side < 2 else Vector3(edge if side == 2 else -edge, 0.05, 0.0)
		_marker.add_child(bar)
	_marker.hide()


func initialize(new_player: Player, new_level: Level, new_camera: Camera) -> void:
	player = new_player
	level = new_level
	camera = new_camera
	camera.map_clicked.connect(select_at_screen)
	camera.map_deselected.connect(clear)
	player.movement_state_changed.connect(_on_state_changed)
	player.construction_state_changed.connect(_on_state_changed)
	player.combat.changed.connect(_on_state_changed)


func retain_for_action(cell: Cell) -> void:
	if _selected_cell == cell and can_select():
		_retained_action_cell = cell


func _can_retain_action() -> bool:
	if not is_instance_valid(player) or not is_instance_valid(_selected_cell) or _retained_action_cell != _selected_cell:
		return false
	if not player.is_inside_tree() or player.get_tree().paused or player.is_dead or player.is_completed or player.is_moving or player._approaching_encounter or player.is_building or player.is_drawing_room or player.trap_roll_pending or player.combat.active:
		return false
	if not is_instance_valid(player.current_cell) or player.global_position.distance_to(player.current_cell.global_position) >= 0.01:
		return false
	return player.ranged_roll_pending or (player.chest_roll_pending and player.ranged_loot_cell == _selected_cell)


func can_select() -> bool:
	if not is_instance_valid(player) or not player.can_interact_room_inventory():
		return false
	for tray: DiceTray in dice_trays:
		if is_instance_valid(tray) and tray.busy:
			return false
	return true


func select_cell(coordinates: Vector2i) -> bool:
	if not can_select() or not level.cells.has(coordinates):
		return false
	var cell: Cell = level.cells[coordinates]
	if cell == player.current_cell:
		clear()
		return true
	if _selected_cell == cell:
		return true
	_selected_cell = cell
	_marker.global_position = cell.global_position
	_marker.show()
	changed.emit(cell)
	return true


func magic_map_rejection_reason() -> String:
	var spell_reason: String = Game.spell_rejection_reason(ObjectCatalog.Objects.MAGIC_MAP)
	if not spell_reason.is_empty():
		return spell_reason
	if not is_instance_valid(player) or not can_select() or not Game.can_change_equipment():
		return "Debes estar parado en el centro de tu sala, fuera del combate y sin acciones ni tiradas pendientes."
	if ObjectCatalog.Objects.MAGIC_MAP not in Game.character.inventory:
		return "El mapa no está en tu inventario."
	var target: Cell = selected_cell
	if not is_instance_valid(target) or level.cells.get(target.grid_position) != target:
		return "Selecciona una casilla sin descubrir de la mazmorra."
	if target.is_revealed:
		return "La casilla seleccionada ya está revelada."
	return ""


func use_teleport_crystal() -> bool:
	if not is_instance_valid(player):
		return false
	return player.use_teleport_crystal(selected_cell)


func use_magic_map() -> bool:
	var reason: String = magic_map_rejection_reason()
	if not reason.is_empty():
		Log.reject(Log.paint("No puedes usar el Mapa mágico: %s" % reason, Log.GOLD))
		return false
	var target: Cell = selected_cell
	# Only transform the layout: preserve theme, contents and special cell flags.
	target.index = RoomCatalog.RoomType.INTERSECTION
	target.quarter_rotation = 0
	target.is_revealed = true
	if Game.remove_object(ObjectCatalog.Objects.MAGIC_MAP):
		Game.events.action_sound_requested.emit(&"magic")
	Log.info("Usas %s: %s se transforma en un cruce revelado (tipo 4). El mapa se consume." % [Log.paint("Mapa mágico", Log.GOLD), Log.paint(str(target.grid_position), Log.GOLD)])
	changed.emit(target)
	return true


func select_at_screen(screen_position: Vector2) -> void:
	if not can_select():
		return
	# Pick the grid plane, not visible meshes: unrevealed cells have no mesh.
	var origin: Vector3 = camera.camera.project_ray_origin(screen_position)
	var ray: Vector3 = camera.camera.project_ray_normal(screen_position)
	if absf(ray.y) < 0.0001:
		return
	var depth: float = (level.global_position.y - origin.y) / ray.y
	if depth < 0.0:
		return
	var point: Vector3 = level.to_local(origin + ray * depth)
	var coordinates: Vector2i = Vector2i(floori(point.x / Level.CELL_SIZE + 0.5), floori(point.z / Level.CELL_SIZE + 0.5))
	select_cell(coordinates)


func clear() -> void:
	if _selected_cell == null:
		return
	_selected_cell = null
	_retained_action_cell = null
	_marker.hide()
	changed.emit(null)


func _on_state_changed() -> void:
	if _selected_cell != null and not can_select() and not _can_retain_action():
		clear()


func _process(_delta: float) -> void:
	# Also covers pause, death/completion and independently operated dice trays.
	_on_state_changed()
