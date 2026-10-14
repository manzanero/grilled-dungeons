class_name DungeonHUD
extends CanvasLayer
## UI only. The parent owns reveal rules, combat and ability execution.
## Add to the tree, then initialize(world) after the player's setup.

const GOLD := Color("c6a65d")
const INK := Color("14151bf2")
const DIRECTIONS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var _world: World
var _player: Player
var _root: Control
var _left: PanelContainer
var _right: PanelContainer
var _bottom: HBoxContainer
var _identity: Label
var _health_text: Label
var _health: ProgressBar
var _stats: Label
var _ability: Label
var _ring: Label
var _slots: Array[Label] = []
var _cell_title: Label
var _journal: RichTextLabel
var _messages: Array[String] = []
var _direction: OptionButton
var _rotation: OptionButton
var _reveal: Button
var _preview: SubViewport
var _model: MeshInstance3D
var _preview_camera: Camera3D
var _rows: Dictionary = {}
var _preview_key: String = ""

func _ready() -> void:
	_build()

func initialize(world: World) -> void:
	_disconnect_player()
	_world = world
	if not is_instance_valid(_root):
		_build()
	if is_instance_valid(_world):
		_player = _world.player
	if is_instance_valid(_player):
		_player.cell_changed.connect(_on_cell_changed)
		_player.ring_collected.connect(_on_ring_collected)
		_player.exit_locked.connect(_on_exit_locked)
		# Catch a ring collected before HUD initialization; never award an inventory item.
		if _player.has_ring:
			GameSession.character["has_ring"] = true
	add_log("Misión: encuentra el anillo y alcanza la salida.")
	add_log("Las definiciones Pendiente bloquean la revelación; completa las tablas de la mazmorra.")
	refresh()

func _disconnect_player() -> void:
	if not is_instance_valid(_player):
		return
	if _player.cell_changed.is_connected(_on_cell_changed):
		_player.cell_changed.disconnect(_on_cell_changed)
	if _player.ring_collected.is_connected(_on_ring_collected):
		_player.ring_collected.disconnect(_on_ring_collected)
	if _player.exit_locked.is_connected(_on_exit_locked):
		_player.exit_locked.disconnect(_on_exit_locked)
	_player = null

func _exit_tree() -> void:
	_disconnect_player()

func add_log(message: String) -> void:
	_messages.append(message)
	if _messages.size() > 80:
		_messages.pop_front()
	if is_instance_valid(_journal):
		# Plain text: names/messages cannot inject BBCode.
		_journal.text = "\n".join(_messages)

func refresh() -> void:
	if not is_instance_valid(_root):
		return
	var character: Dictionary = GameSession.character
	_identity.text = "%s\n%s" % [_text(character.get("name", "")), _text(character.get("archetype", ""))]
	_health_text.text = "Salud: %s / %s" % [_number(character.get("health", -1)), _number(character.get("max_health", -1))]
	var maximum: float = float(character.get("max_health", -1))
	_health.visible = maximum > 0.0 and float(character.get("health", -1)) >= 0.0
	_health.max_value = maxf(maximum, 1.0)
	_health.value = maxf(float(character.get("health", -1)), 0.0)
	_stats.text = "Vidas: %s\nCuerpo a cuerpo: base %s + equipo %s\nArmadura: %s" % [_number(character.get("lives", -1)), _number(character.get("base_melee", -1)), _number(character.get("equipment_melee", -1)), _number(character.get("armor", -1))]
	_ability.text = "%s\nEjecución de habilidad: Pendiente" % _text(character.get("ability", ""))
	_ring.text = "Anillo: %s" % ("Obtenido" if bool(character.get("has_ring", false)) else "Sin obtener")
	var inventory: Array = character.get("inventory", [])
	for index: int in range(8):
		var item: String = "Vacío"
		if index < inventory.size():
			var value: Variant = inventory[index]
			item = _text(value.get("name", "")) if value is Dictionary else _text(value)
		_slots[index].text = "%d · %s" % [index + 1, item]
		_slots[index].tooltip_text = item
	var metadata: Dictionary = _metadata()
	_refresh_table("rooms", metadata.get("rooms", {}))
	_refresh_table("monsters", metadata.get("monsters", {}))
	_reveal.disabled = not is_instance_valid(_world) or not _world.has_method("reveal_adjacent")
	if is_instance_valid(_player):
		_update_preview(_player.current_cell)
	else:
		_update_preview(null)

func _metadata() -> Dictionary:
	if not is_instance_valid(_world) or not is_instance_valid(_world.current_level):
		return {}
	# Dynamic access allows this HUD to parse independently while the parent adds metadata.
	for property: Dictionary in _world.current_level.get_property_list():
		if property.name == "metadata":
			var value: Variant = _world.current_level.get("metadata")
			if value is Dictionary:
				return value
	return {}

func _text(value: Variant) -> String:
	var result: String = str(value).strip_edges()
	return result if not result.is_empty() else "Pendiente"

func _number(value: Variant) -> String:
	if value == null or (not value is int and not value is float) or float(value) < 0:
		return "Pendiente"
	return str(value)

func _pending(entry: Dictionary, room: bool) -> bool:
	return str(entry.get("name", "")).strip_edges().is_empty() or int(entry.get("max", -1)) < 0 or (room and int(entry.get("mesh", -1)) < 0)

func _refresh_table(key: String, table: Dictionary) -> void:
	var rows: Array = _rows[key]
	for roll: int in range(2, 13):
		var entry: Dictionary = table.get(roll, {})
		var labels: Array = rows[roll - 2]
		var pending: bool = _pending(entry, key == "rooms")
		labels[1].text = _text(entry.get("name", ""))
		labels[1].tooltip_text = labels[1].text
		labels[2].text = "Pendiente" if pending else "%.1f%%" % DungeonDefinition.probability(table, roll)
		labels[2].tooltip_text = "Peso 2d6: %d/36. Probabilidad entre tipos definidos no agotados." % DungeonDefinition.weight(roll)
		labels[3].text = _number(entry.get("max", -1))
		labels[4].text = _number(entry.get("used", -1))
		for label: Label in labels:
			label.modulate = Color("b7ac91") if pending else Color.WHITE

func _on_cell_changed(cell: Cell) -> void:
	add_log("Llegada a %s.%s" % [_player.grid_position, " Encuentro: " + cell.monster.name if cell.monster else ""])
	_update_preview(cell)
	refresh()

func _on_ring_collected(_cell: Cell) -> void:
	# Idempotent: safe if the parent also synchronizes this boolean.
	GameSession.character["has_ring"] = true
	add_log("Anillo obtenido. Ya puedes acceder a la salida.")
	refresh()

func _on_exit_locked(_cell: Cell) -> void:
	add_log("Salida bloqueada: necesitas encontrar el anillo.")

func _on_reveal() -> void:
	if not is_instance_valid(_world) or not _world.has_method("reveal_adjacent"):
		add_log("Revelación: Pendiente de conexión con el mundo.")
		return
	_world.call("reveal_adjacent", DIRECTIONS[_direction.selected], _rotation.selected)
	refresh()

func _style(background: Color, margin: float = 9.0) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = GOLD.darkened(0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

func _label(parent: Node, text: String, gold: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", GOLD if gold else Color("e0ddd4"))
	parent.add_child(label)
	return label

func _wrapped(parent: Node, text: String) -> Label:
	var label: Label = _label(parent, text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _panel(parent: Node) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(INK))
	parent.add_child(panel)
	return panel

func _scroll_column(panel: PanelContainer) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 5)
	scroll.add_child(column)
	return column

func _build() -> void:
	if is_instance_valid(_root):
		return
	layer = 10
	_root = Control.new()
	_root.name = "HUDRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme: Theme = Theme.new()
	theme.default_font_size = 13
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, _style(Color("242329"), 5))
		theme.set_stylebox("hover", type, _style(Color("3c3526"), 5))
		theme.set_stylebox("pressed", type, _style(Color("51452c"), 5))
		theme.set_color("font_color", type, GOLD)
	_root.theme = theme
	add_child(_root)
	_left = _panel(_root)
	_left.name = "CharacterPanel"
	var left_column: VBoxContainer = _scroll_column(_left)
	_label(left_column, "PERSONAJE", true)
	_identity = _wrapped(left_column, "Pendiente")
	_health_text = _label(left_column, "Salud: Pendiente")
	_health = ProgressBar.new()
	_health.custom_minimum_size.y = 10
	_health.show_percentage = false
	_health.add_theme_stylebox_override("background", _style(Color("29242a"), 0))
	_health.add_theme_stylebox_override("fill", _style(Color("944d48"), 0))
	left_column.add_child(_health)
	_stats = _wrapped(left_column, "")
	_label(left_column, "HABILIDAD", true)
	_ability = _wrapped(left_column, "Ejecución: Pendiente")
	_label(left_column, "INVENTARIO · 8 ESPACIOS", true)
	var inventory_grid: GridContainer = GridContainer.new()
	inventory_grid.columns = 2
	left_column.add_child(inventory_grid)
	for index: int in range(8):
		var slot: PanelContainer = _panel(inventory_grid)
		slot.add_theme_stylebox_override("panel", _style(Color("212127"), 4))
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label: Label = _label(slot, "%d · Vacío" % [index + 1])
		label.clip_text = true
		label.custom_minimum_size = Vector2(75, 21)
		_slots.append(label)
	_ring = _label(left_column, "Anillo: Sin obtener", true)
	_right = _panel(_root)
	_right.name = "MissionPanel"
	var right_column: VBoxContainer = _scroll_column(_right)
	_cell_title = _label(right_column, "CASILLA ACTUAL", true)
	var preview_container: SubViewportContainer = SubViewportContainer.new()
	preview_container.custom_minimum_size = Vector2(0, 125)
	preview_container.stretch = true
	preview_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_column.add_child(preview_container)
	_preview = SubViewport.new()
	_preview.size = Vector2i(240, 125)
	_preview.own_world_3d = true
	_preview.gui_disable_input = true
	preview_container.add_child(_preview)
	_model = MeshInstance3D.new()
	_preview.add_child(_model)
	_preview_camera = Camera3D.new()
	_preview_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_preview_camera.current = true
	_preview.add_child(_preview_camera)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_energy = 1.5
	_preview.add_child(light)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 135, 0)
	fill.light_energy = 0.65
	_preview.add_child(fill)
	_label(right_column, "MISIÓN · DIARIO", true)
	_journal = RichTextLabel.new()
	_journal.custom_minimum_size.y = 90
	_journal.scroll_following = true
	_journal.text = "\n".join(_messages)
	right_column.add_child(_journal)
	_label(right_column, "REVELAR CASILLA ADYACENTE", true)
	var selectors: HBoxContainer = HBoxContainer.new()
	right_column.add_child(selectors)
	_direction = OptionButton.new()
	_direction.name = "CardinalSelector"
	for caption: String in ["Norte", "Este", "Sur", "Oeste"]:
		_direction.add_item(caption)
	_direction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selectors.add_child(_direction)
	_rotation = OptionButton.new()
	_rotation.name = "RotationSelector"
	for turn: int in range(4):
		_rotation.add_item("%d°" % (turn * 90))
	_rotation.tooltip_text = "Rotación de la nueva casilla (cuartos de vuelta)."
	selectors.add_child(_rotation)
	_reveal = Button.new()
	_reveal.name = "RevealButton"
	_reveal.text = "Revelar"
	_reveal.focus_mode = Control.FOCUS_NONE
	_reveal.pressed.connect(_on_reveal)
	right_column.add_child(_reveal)
	_bottom = HBoxContainer.new()
	_bottom.name = "ProbabilityTables"
	_bottom.add_theme_constant_override("separation", 8)
	_root.add_child(_bottom)
	_build_table("rooms", "SALAS · 2d6")
	_build_table("monsters", "MONSTRUOS · 2d6")
	get_viewport().size_changed.connect(_layout)
	_layout()
	refresh()

func _build_table(key: String, title: String) -> void:
	var panel: PanelContainer = _panel(_bottom)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column: VBoxContainer = VBoxContainer.new()
	panel.add_child(column)
	_label(column, title, true)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	scroll.add_child(grid)
	for heading: String in ["2d6", "Tipo", "Prob.", "Máx.", "Usados"]:
		_label(grid, heading, true)
	var rows: Array = []
	for roll: int in range(2, 13):
		var labels: Array[Label] = []
		for value: String in [str(roll), "Pendiente", "Pendiente", "Pendiente", "Pendiente"]:
			labels.append(_label(grid, value))
		labels[1].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		labels[1].custom_minimum_size.x = 105
		labels[1].clip_text = true
		rows.append(labels)
	_rows[key] = rows
	if key == "monsters":
		for value: String in ["—", "Dragón rojo", "Fijo", "1", "1"]:
			var label: Label = _label(grid, value)
			label.add_theme_color_override("font_color", Color("ef8372"))
			label.tooltip_text = "Un dragón rojo fijo en la salida; fuera de la tabla 2d6. Combate pendiente."

func _layout() -> void:
	if not is_instance_valid(_root):
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	# Scale only the UI on very small windows; never modify root viewport settings.
	var factor: float = minf(1.0, minf(viewport_size.x / 900.0, viewport_size.y / 540.0))
	factor = maxf(factor, 0.1)
	_root.scale = Vector2.ONE * factor
	_root.size = viewport_size / factor
	var area: Vector2 = _root.size
	var width: float = clampf(area.x * 0.22, 230.0, 270.0)
	var bottom_height: float = clampf(area.y * 0.27, 150.0, 190.0)
	var top_height: float = area.y - bottom_height - 24.0
	_left.position = Vector2(8, 8)
	_left.size = Vector2(width, top_height)
	_right.position = Vector2(area.x - width - 8, 8)
	_right.size = Vector2(width, top_height)
	_bottom.position = Vector2(8, area.y - bottom_height - 8)
	_bottom.size = Vector2(area.x - 16, bottom_height)

func _update_preview(cell: Cell) -> void:
	if not is_instance_valid(cell) or not cell.is_revealed:
		_model.mesh = null
		_preview_key = ""
		_cell_title.text = "CASILLA · Pendiente"
		return
		
	var key: String = "%d:%d" % [cell.index, cell.quarter_rotation]
	_cell_title.text = "CASILLA · %s · %d°" % [cell.index, cell.quarter_rotation * 90]
	if key == _preview_key:
		return
		
	_preview_key = key
	_model.mesh = load(cell.room.mesh_path) as Mesh
	_model.rotation.y = deg_to_rad(float(cell.quarter_rotation * 90))
	if _model.mesh == null:
		_cell_title.text = "CASILLA · Malla Pendiente"
		return
	# Center and frame arbitrary OBJ dimensions, including quarter-turn rotations.
	var bounds: AABB = _model.mesh.get_aabb()
	var center: Vector3 = bounds.get_center()
	_model.position = -(_model.basis * center)
	var span: float = maxf(bounds.size.length(), 1.0)
	_preview_camera.size = span * 1.15
	_preview_camera.position = Vector3(0.8, 1.1, 1.0).normalized() * span * 2.0
	_preview_camera.far = maxf(100.0, span * 5.0)
	_preview_camera.look_at(Vector3.ZERO, Vector3.UP)
