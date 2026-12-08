class_name RoomHud
extends PanelContainer

signal displayed_enemy_changed(enemy: MonsterCatalog.MonsterDefinition)

const KEYS = {Vector2i.UP: "W / ↑", Vector2i.DOWN: "S / ↓", Vector2i.LEFT: "A / ←", Vector2i.RIGHT: "D / →"}
const ROOM_NAMES = ["Sala", "Pasillo", "Esquina", "Bifurcación", "Cruce", "Bloque"]
var player: Player
var construction: DungeonConstruction
var selection: CellSelection
const CONTENT_NAMES = ["Sala Despejada", "Sala con monstruo", "Trampa de cepo", "Trampa de lanzas", "Trampa de cuchillas", "Trampa de fuego", "Gas venenoso", "Niebla ácida", "Pozo", "Sala con cofre", "Poza curativa", "Enredaderas mágicas"]
var _displayed_enemy: MonsterCatalog.MonsterDefinition
const DETAILS_SCENE: PackedScene = preload("res://ui/dungeon_ui/item_card/object_details.tscn")
var object_details: ObjectDetails
var _room_cards: Array[ObjectCard] = []

@onready var room_inventory_container: HFlowContainer = %InventoryContainer
@onready var room_inventory_panel: PanelContainer = %InventoryPanel
@onready var room_actions: VBoxContainer = %RoomActions
@onready var room_name_label: Label = %RoomNameLabel
@onready var selection_label: Label = %SelectionLabel

@onready var content_status_label: Label = get_node_or_null("%ContentStatusLabel") as Label
@onready var healing_pool_actions: VBoxContainer = %HealingPoolActions
@onready var healing_pool_drink_button: Button = $MarginContainer2/VBoxContainer/RoomActions/HealingPoolActions/C/ActivationButton
@onready var chest_actions: VBoxContainer = %ChestActions
@onready var chest_open_button: Button = $MarginContainer2/VBoxContainer/RoomActions/ChestActions/C/ActivationButton
@onready var enemy_stats: VBoxContainer = %EnemyStats
@onready var enemy_name_label: Label = %EnemyNameLabel
@onready var enemy_texture_rect: TextureRect = $MarginContainer2/VBoxContainer/EnemyStats/HBoxContainer/EnemyTextureRect
@onready var health_bar: ProgressBar = %HealthBar
@onready var current_health_label: Label = %CurrentHealthLabel
@onready var max_health_label: Label = %MaxHealthLabel
@onready var bonus_label: Label = %BonusLabel
@onready var armor_label: Label = %ArmorLabel



func _ready() -> void:
	object_details = DETAILS_SCENE.instantiate() as ObjectDetails
	add_child(object_details)
	for card: ObjectCard in room_inventory_container.get_children():
		card.room_item = true
		card.pickup_requested.connect(_on_pickup_requested)
		card.inspection_requested.connect(_on_room_inspection_requested)
		_room_cards.append(card)
	Game.events.enemy_stats_changed.connect(_refresh)
	Game.events.inventory_changed.connect(_refresh)
	Game.events.stats_changed.connect(_refresh)
	chest_open_button.pressed.connect(_on_open_chest_pressed)
	healing_pool_drink_button.pressed.connect(_on_drink_healing_pool_pressed)
	# Keep authored disabled visuals, but explain explicit local clicks on unavailable actions.
	healing_pool_drink_button.gui_input.connect(_on_unavailable_action_input.bind(healing_pool_drink_button, true))
	chest_open_button.gui_input.connect(_on_unavailable_action_input.bind(chest_open_button, false))
	

func bind_player(new_player: Player, new_construction: DungeonConstruction = null, new_selection: CellSelection = null) -> void:
	if is_instance_valid(selection) and selection.changed.is_connected(_on_cell_changed):
		selection.changed.disconnect(_on_cell_changed)
	if is_instance_valid(player):
		if player.combat.changed.is_connected(_refresh):
			player.combat.changed.disconnect(_refresh)
		if player.cell_changed.is_connected(_on_cell_changed):
			player.cell_changed.disconnect(_on_cell_changed)
		if player.construction_state_changed.is_connected(_refresh):
			player.construction_state_changed.disconnect(_refresh)
		if player.room_inventory_changed.is_connected(_on_cell_changed):
			player.room_inventory_changed.disconnect(_on_cell_changed)
		if player.movement_state_changed.is_connected(_refresh):
			player.movement_state_changed.disconnect(_refresh)
			
	player = new_player
	construction = new_construction
	selection = new_selection
	if is_instance_valid(selection):
		selection.changed.connect(_on_cell_changed)
	player.combat.changed.connect(_refresh)
	player.cell_changed.connect(_on_cell_changed)
	player.construction_state_changed.connect(_refresh)
	player.room_inventory_changed.connect(_on_cell_changed)
	player.movement_state_changed.connect(_refresh)
	object_details.bind_player(player)
	_refresh()


func _on_unavailable_action_input(event: InputEvent, button: Button, pool: bool) -> void:
	if not button.disabled or _is_inspecting() or not is_instance_valid(player):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if pool:
			player.drink_healing_pool()
		else:
			player.open_chest()
		_refresh()


func _on_drink_healing_pool_pressed() -> void:
	if not _is_inspecting() and is_instance_valid(player):
		player.drink_healing_pool()
		_refresh()


func _process(_delta: float) -> void:
	if is_instance_valid(player) and healing_pool_actions.is_visible_in_tree():
		var inspecting: bool = _is_inspecting()
		var cell: Cell = selection.selected_cell if inspecting else player.current_cell
		_refresh_healing_pool_button(cell, inspecting)


func _refresh_healing_pool_button(cell: Cell, inspecting: bool) -> void:
	healing_pool_drink_button.disabled = inspecting or not player.can_drink_healing_pool()
	if cell.healing_pool_used:
		healing_pool_drink_button.tooltip_text = "Esta poza está agotada."
	elif inspecting:
		healing_pool_drink_button.tooltip_text = "Debes estar en el centro de esta sala para beber."
	elif player.combat.health >= int(Game.character.max_health):
		healing_pool_drink_button.tooltip_text = "Ya tienes la salud completa. La poza no se gasta."
	else:
		healing_pool_drink_button.tooltip_text = "Beber: recuperas toda tu salud hasta el máximo actual. Un uso por poza; fuera de combate y sin acciones pendientes."


func _on_open_chest_pressed() -> void:
	if _is_inspecting():
		return
	if is_instance_valid(player):
		player.open_chest()
		_refresh()


func _on_pickup_requested(index: int) -> void:
	if _is_inspecting():
		return
	if is_instance_valid(player):
		player.pick_up_room_object(index)


func _on_room_inspection_requested(index: int) -> void:
	if _is_inspecting():
		return
	if is_instance_valid(player):
		object_details.show_room_object(index, player.current_cell)


func _is_inspecting() -> bool:
	return is_instance_valid(selection) and selection.selected_cell != null


func _refresh_room_inventory(cell: Cell, inspecting: bool) -> void:
	var available: bool = not inspecting and player.can_interact_room_inventory()
	for slot: int in _room_cards.size():
		var card: ObjectCard = _room_cards[slot]
		card.visible = cell.is_revealed and slot < cell.room_inventory.size()
		card.activation_button.disabled = not available
		if card.visible:
			card.initialize(cell.room_inventory[slot], false)


func _on_cell_changed(_cell: Cell) -> void:
	_refresh()


func _update_displayed_enemy(enemy: MonsterCatalog.MonsterDefinition) -> void:
	if enemy == _displayed_enemy:
		return
		
	_displayed_enemy = enemy
	displayed_enemy_changed.emit(enemy)


func _refresh() -> void:
	if not is_instance_valid(player):
		return
	var combat: CombatEncounter = player.combat
	var inspecting: bool = _is_inspecting()
	var cell: Cell = selection.selected_cell if inspecting else player.current_cell
	var coordinates: Vector2i = cell.grid_position
	var encounter_visible: bool = combat.enemy != null and (combat.active or player.is_dead)
	var preview_visible: bool = player.is_building and is_instance_valid(construction) and is_instance_valid(construction.preview)
	if content_status_label != null:
		content_status_label.text = player.environment_message
		content_status_label.visible = not inspecting and not player.environment_message.is_empty() and not preview_visible and not player.is_drawing_room and not combat.active
	_refresh_room_inventory(cell, inspecting)
	var has_chest: bool = cell.is_revealed and cell.room_content == RoomCatalog.RoomContent.TREASSURE
	room_actions.visible = inspecting or player.is_at_room_center()
	chest_actions.visible = room_actions.visible and has_chest
	var has_pool: bool = cell.is_revealed and cell.room_content == RoomCatalog.RoomContent.HEALING_POOL
	healing_pool_actions.visible = room_actions.visible and has_pool
	_refresh_healing_pool_button(cell, inspecting)
	selection_label.visible = inspecting
	selection_label.text = "Casilla (%d, %d) · Selección" % [coordinates.x, coordinates.y] if inspecting else ""
	room_name_label.text = "Sala con cofre" if has_chest else "Sala Despejada"
	if inspecting:
		room_name_label.text = str(CONTENT_NAMES[int(cell.room_content)]) if cell.is_revealed else "Casilla sin descubrir"
		if cell.is_revealed and cell.is_exit:
			room_name_label.text = "Salida"
		elif cell.is_revealed and cell.has_ring:
			room_name_label.text = "Sala con anillo"
	if cell.is_revealed and cell.room_content == RoomCatalog.RoomContent.VINES and not cell.is_exit and not cell.has_ring:
		room_name_label.text = "Enredaderas mágicas"
	if has_pool and not cell.is_exit and not cell.has_ring:
		room_name_label.text = "Poza curativa (agotada)" if cell.healing_pool_used else "Poza curativa"
	if cell.is_rockfall:
		room_name_label.text = "Sala derrumbada (X)"
	chest_open_button.disabled = inspecting or not player.can_open_chest()
	
	var enemy_health: int = 0
	var enemy: MonsterCatalog.MonsterDefinition
	if inspecting:
		if cell.is_revealed:
			enemy = cell.get_encounter()
	elif preview_visible:
		coordinates += player.construction_direction
		cell = construction.preview
		enemy = cell.monster
		
	elif encounter_visible:
		coordinates += player.combat_direction
		cell = player.level.cells.get(coordinates, cell) as Cell
		enemy = combat.enemy
		enemy_health = combat.enemy_health
		
	else:
		enemy = cell.get_encounter()
			
	if enemy != null and (preview_visible or not encounter_visible):
		enemy_health = enemy.max_health if preview_visible else cell.get_encounter_health()

	# Consultation never prepares/cancels combat dice or changes the encounter.
	if not inspecting:
		_update_displayed_enemy(enemy)
		
	var show_enemy: bool = enemy != null
	enemy_stats.visible = show_enemy
	if not show_enemy or enemy.texture_path.is_empty():
		enemy_texture_rect.texture = null
	elif enemy_texture_rect.texture == null or enemy_texture_rect.texture.resource_path != enemy.texture_path:
		enemy_texture_rect.texture = load(enemy.texture_path) as Texture2D
	if show_enemy:
		enemy_name_label.text = str(enemy.name)
		health_bar.max_value = enemy.max_health
		health_bar.value = enemy_health
		current_health_label.text = str(enemy_health)
		max_health_label.text = str(enemy.max_health)
		bonus_label.text = str(combat.enemy_bonus if encounter_visible and not inspecting and not preview_visible else enemy.bonus)
		armor_label.text = str(enemy.armor)
