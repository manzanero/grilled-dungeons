class_name DungeonUi
extends Control

@onready var world_area: Control = %WorldArea
@onready var render_surface: Control = %RenderSurface
@onready var build_status: Label = %BuildStatus
@onready var world: World = %World
@onready var monster_cards: Control = %MonsterCards
@onready var room_cards: Control = %RoomCards

# world resolution
var _resolution_update_queued: bool = false

func _ready() -> void:
	
	# game representation
	_on_start_game(world.level.metadata)
	world.monsters_updated.connect(_on_update_monsters)
	world.construction.cell_built.connect(_on_room_built)
	
	# world resolution
	world_area.resized.connect(_queue_world_resolution_update)
	get_viewport().size_changed.connect(_queue_world_resolution_update)
	_queue_world_resolution_update()

func _on_control_message(message: String) -> void:
	build_status.text = message
	
	
#region game representation

func _on_start_game(game_data: Dictionary):
	_on_start_monsters(game_data.monsters)
	_on_start_rooms(game_data.rooms)


func _on_start_rooms(rooms_data: Dictionary) -> void:
	for roll: int in rooms_data:
		var room: Dictionary = rooms_data[roll]
		var definition: RoomCatalog.RoomDefinition = RoomCatalog.get_by_index(int(room.get("index", 0)))
		var room_card: RoomCard = room_cards.get_node("RoomCard%s" % roll) as RoomCard
		room_card.room_roll = roll
		room_card.room_texture_path = "res://resources/rooms/previews/" + definition.mesh_path.get_file().get_basename() + ".png"
		room_card.room_content = int(room.get("content", 0)) as RoomCatalog.RoomContent
	_on_update_rooms(rooms_data)


func _on_update_rooms(rooms_data: Dictionary) -> void:
	for roll: int in rooms_data:
		var room: Dictionary = rooms_data[roll]
		var room_card: RoomCard = room_cards.get_node("RoomCard%s" % roll) as RoomCard
		room_card.room_count = int(room.get("count", 0))
		room_card.room_used = int(room.get("used", 0))
		room_card.room_consumed = int(room.get("consumed", 0))


func _on_room_built(_cell: Cell) -> void:
	_on_update_rooms(world.level.metadata.rooms)


func _on_start_monsters(monters_data: Dictionary):
	_on_update_monsters(monters_data)
	
	for roll in monters_data:
		var monster: Dictionary = monters_data[roll]
		var monster_data: Dictionary = monster.data
		var monster_card: MonsterCard = monster_cards.get_node("MonsterCard%s" % roll)
		monster_card.monster_name = monster_data.get("name")
		monster_card.monster_health = monster_data.get("health")
		monster_card.monster_dice = monster_data.get("dice")
		monster_card.monster_bonus = monster_data.get("bonus")
		monster_card.monster_texture_path = monster_data.get("texture_path")


func _on_update_monsters(monters_data: Dictionary):
	for roll in monters_data:
		var monster: Dictionary = monters_data[roll]
		var monster_card: MonsterCard = monster_cards.get_node("MonsterCard%s" % roll)
		monster_card.monster_count = monster.get("count")
		monster_card.monster_used = monster.get("used")
		monster_card.monster_killed = monster.get("killed", 0)

#endregion


#region world resolution

func _queue_world_resolution_update() -> void:
	if _resolution_update_queued:
		return
		
	_resolution_update_queued = true
	_apply_world_resolution_update.call_deferred()

func _apply_world_resolution_update() -> void:
	_resolution_update_queued = false
	_update_world_resolution()

func _update_world_resolution() -> void:
	var screen_transform: Transform2D = get_viewport().get_screen_transform() * world_area.get_global_transform_with_canvas()
	var pixel_scale := Vector2(screen_transform.x.length(), screen_transform.y.length())
	if pixel_scale.x <= 0.0 or pixel_scale.y <= 0.0 or world_area.size.x <= 0.0 or world_area.size.y <= 0.0:
		return
		
	var pixel_size: Vector2 = Vector2(maxf(2.0, roundf(world_area.size.x * pixel_scale.x)), maxf(2.0, roundf(world_area.size.y * pixel_scale.y)))
	var surface_scale: Vector2 = world_area.size / pixel_size
	if render_surface.size != pixel_size:
		render_surface.size = pixel_size
	if render_surface.scale != surface_scale:
		render_surface.scale = surface_scale

#endregion
