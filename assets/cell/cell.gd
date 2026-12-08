class_name Cell
extends Node3D

signal monster_walk_finished()
signal monster_walk_state_changed(walking: bool)
# Instance health travels with the monster; catalog definitions remain immutable.
var monster_health: int = -1
var monster_entry_pending: bool = false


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
var is_exit: bool = false:
	set(value):
		is_exit = value
		_queue_floor_update()
var is_start: bool = false
var has_ring: bool = false:
	set(value):
		has_ring = value
		_queue_floor_update()
var is_cavern: bool = false
var is_rockfall: bool = false
# Optional replacement for the normal X mesh; no model is required to play.
@export var rockfall_mesh: Mesh:
	set(value):
		rockfall_mesh = value
		_queue_floor_update()
# A ranged attack can attract the dragon without moving the exit itself.
var dragon_origin: Cell
var dragon_location: Cell
# One definition per exit; repeated queries must identify the same encounter.
var _exit_dragon_definition: MonsterCatalog.MonsterDefinition
var dragon_cleared: bool = false:
	set(value):
		dragon_cleared = value
		_queue_floor_update()

var monster: MonsterCatalog.MonsterDefinition:
	set(value):
		monster = value
		_queue_floor_update()
		
var room_content: RoomCatalog.RoomContent = RoomCatalog.RoomContent.EMPTY:
	set(value):
		room_content = value
		_queue_floor_update()
		
var room_roll: int = -1
var monster_roll: int = -1
var chest_object_index: int = -1

const INVENTORY_CAPACITY = 4
var room_inventory: Array[int] = []:
	set(value):
		room_inventory = value
		_queue_floor_update()
var treasures_remaining: int = 0
var healing_pool_used: bool = false

var room: RoomCatalog.RoomDefinition
var _update_pending: bool = false
var is_rotating: bool = false
var is_monster_walking: bool = false:
	set(value):
		if is_monster_walking == value:
			return
		is_monster_walking = value
		monster_walk_state_changed.emit(value)
var _monster_walk_tween: Tween
var _monster_rest_position: Vector3 = Vector3.ZERO

@onready var mesh_instance: MeshInstance3D = %MeshInstance
@onready var ring_placeholder: MeshInstance3D = $Contents/Ring
@onready var monster_placeholder: Sprite3D = $Contents/Monster
@onready var dragon_placeholder: Sprite3D = $Contents/Dragon
@onready var special_placeholder: Sprite3D = $Contents/Special
@onready var floor_item_sprites: Array[Sprite3D] = [%Sprite0, %Sprite1, %Sprite2, %Sprite3]


func get_encounter() -> MonsterCatalog.MonsterDefinition:
	if is_rockfall:
		return null
	if monster != null:
		return monster
	if is_exit and not dragon_cleared and not is_instance_valid(dragon_location):
		if _exit_dragon_definition == null:
			_exit_dragon_definition = MonsterCatalog.get_by_index(0)
		return _exit_dragon_definition
	return null


func get_encounter_health() -> int:
	var encounter: MonsterCatalog.MonsterDefinition = get_encounter()
	if encounter == null:
		return 0
	return encounter.max_health if monster_health < 0 else monster_health


func collapse_by_rocks() -> void:
	_stop_monster_walk()
	is_rockfall = true
	monster_health = -1
	monster_entry_pending = false
	index = RoomCatalog.RoomType.BLOCK
	room_content = RoomCatalog.RoomContent.EMPTY
	monster = null
	chest_object_index = -1
	room_inventory.clear()
	treasures_remaining = 0
	_queue_floor_update()


func clear_encounter() -> void:
	_stop_monster_walk()
	# Called only after victory; encounter health never modifies catalog data.
	monster_health = -1
	monster_entry_pending = false
	monster = null
	if room_content == RoomCatalog.RoomContent.MONSTER:
		room_content = RoomCatalog.RoomContent.EMPTY
	if is_exit:
		dragon_cleared = true
	if is_instance_valid(dragon_origin):
		dragon_origin.dragon_cleared = true
		dragon_origin.dragon_location = null
		dragon_origin = null


func _ready() -> void:
	_queue_floor_update()
	

func initialize(new_index: int, new_quarter_rotation: int, revealed: bool = true, new_theme: int = 0) -> void:
	_stop_monster_walk()
	is_rockfall = false
	monster_health = -1
	monster_entry_pending = false
	is_revealed = revealed
	room_content = RoomCatalog.RoomContent.EMPTY
	room_roll = -1
	monster_roll = -1
	chest_object_index = -1
	dragon_origin = null
	dragon_location = null
	_exit_dragon_definition = null
	room_inventory.clear()
	treasures_remaining = 0
	healing_pool_used = false
	theme = new_theme
	index = new_index
	quarter_rotation = new_quarter_rotation
	

func animate_quarter_rotation(new_rotation: int, steps: int, duration: float = 0.2) -> void:
	if is_rotating:
		return
	# Apply any pending initial mesh/orientation before starting the tween.
	_update()
	var start_angle: float = mesh_instance.rotation.y
	is_rotating = true
	quarter_rotation = posmod(new_rotation, 4)
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(mesh_instance, "rotation:y", start_angle - steps * PI / 2.0, duration)
	await tween.finished
	# Normalize the numeric angle without changing the final visual orientation.
	mesh_instance.rotation.y = quarter_rotation * deg_to_rad(-90)
	is_rotating = false


func walk_monster_from(start_world_position: Vector3, speed: float) -> void:
	_stop_monster_walk()
	if monster == null:
		return
	_monster_rest_position = monster_placeholder.position
	var sprite_parent: Node3D = monster_placeholder.get_parent() as Node3D
	var start_position: Vector3 = sprite_parent.to_local(start_world_position)
	var duration: float = start_position.distance_to(_monster_rest_position) / maxf(speed, 0.1)
	is_monster_walking = duration > 0.001
	# Move and reset the interpolation history before revealing this cell's sprite.
	monster_placeholder.position = start_position if is_monster_walking else _monster_rest_position
	monster_placeholder.reset_physics_interpolation()
	_update()
	if not is_monster_walking:
		return
	_monster_walk_tween = create_tween()
	_monster_walk_tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_monster_walk_tween.set_trans(Tween.TRANS_LINEAR)
	_monster_walk_tween.tween_property(monster_placeholder, "position", _monster_rest_position, duration)
	_monster_walk_tween.finished.connect(_on_monster_walk_finished)


func _on_monster_walk_finished() -> void:
	monster_placeholder.position = _monster_rest_position
	_monster_walk_tween = null
	is_monster_walking = false
	monster_walk_finished.emit()


func _stop_monster_walk() -> void:
	if _monster_walk_tween != null:
		_monster_walk_tween.kill()
		_monster_walk_tween = null
	if is_monster_walking and is_instance_valid(monster_placeholder):
		monster_placeholder.position = _monster_rest_position
	is_monster_walking = false


func _exit_tree() -> void:
	_stop_monster_walk()


func get_openned_ways() -> Array:
	return room.get_openned_ways(quarter_rotation)
	

func _queue_floor_update() -> void:
	if _update_pending:
		return
		
	_update_pending = true
	_update.call_deferred()


func _update_monster_sprite(sprite: Sprite3D, definition: MonsterCatalog.MonsterDefinition, world_size: float) -> void:
	var texture_path: String = str(definition.texture_path)
	if sprite.texture != null and sprite.texture.resource_path == texture_path:
		return
	sprite.texture = load(texture_path) as Texture2D
	if sprite.texture != null:
		# Same world footprint for different image sizes, preserving proportions.
		var longest_side: int = maxi(sprite.texture.get_width(), sprite.texture.get_height())
		sprite.pixel_size = world_size / maxi(longest_side, 1)


func refresh_floor_objects() -> void:
	if not is_node_ready():
		return
	for slot: int in range(floor_item_sprites.size()):
		var sprite: Sprite3D = floor_item_sprites[slot]
		var texture: Texture2D = null
		if is_revealed and not is_rockfall and slot < room_inventory.size():
			texture = ObjectCatalog.get_texture(room_inventory[slot])
		sprite.texture = texture
		sprite.visible = texture != null
		if texture != null:
			# Equal world footprint for each atlas icon; Marker transforms stay authored.
			sprite.pixel_size = 1.0 / maxi(maxi(texture.get_width(), texture.get_height()), 1)


func _update() -> void:
	_update_pending = false
	
	if not is_instance_valid(mesh_instance):
		return
	refresh_floor_objects()
		
	special_placeholder.visible = is_revealed and not is_exit and (monster == null or room_content == RoomCatalog.RoomContent.VINES) and room_content >= RoomCatalog.RoomContent.SPRING_TRAP
	special_placeholder.position = Vector3(1.0, 0.9, 0.7) if room_content == RoomCatalog.RoomContent.VINES else Vector3(0, 0.9, 0)
	if special_placeholder.visible:
		var content_texture: Texture2D = RoomCatalog.get_content_texture(room_content)
		special_placeholder.texture = content_texture
		if content_texture != null:
			special_placeholder.pixel_size = 1.8 / maxi(content_texture.get_width(), content_texture.get_height())
	else:
		special_placeholder.texture = null
	ring_placeholder.visible = is_revealed and has_ring and not is_rockfall
	dragon_placeholder.visible = is_revealed and is_exit and not dragon_cleared and not is_instance_valid(dragon_location) and not is_rockfall
	monster_placeholder.visible = is_revealed and monster != null and not is_exit
	if monster_placeholder.visible:
		_update_monster_sprite(monster_placeholder, monster, 2.6 if is_instance_valid(dragon_origin) else 1.8)
	else:
		monster_placeholder.texture = null
	if dragon_placeholder.visible:
		_update_monster_sprite(dragon_placeholder, MonsterCatalog.get_by_index(0), 2.6)
	if not is_revealed:
		mesh_instance.mesh = null
		return
		
	var cell_mesh: Mesh = rockfall_mesh if is_rockfall and rockfall_mesh != null else load(room.mesh_path) as Mesh
	mesh_instance.mesh = cell_mesh
	mesh_instance.position = Vector3(0, -1, 0)
	if not is_rotating:
		mesh_instance.rotation.y = quarter_rotation * deg_to_rad(-90)
