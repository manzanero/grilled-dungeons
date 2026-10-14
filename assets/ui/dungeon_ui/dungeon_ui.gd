class_name DungGGeonUi
extends Control

@onready var world_area: Control = %WorldArea
@onready var render_surface: Control = %RenderSurface
@onready var build_status: Label = %BuildStatus
@onready var world: World = %World

var _resolution_update_queued: bool = false

func _ready() -> void:
	world_area.resized.connect(_queue_world_resolution_update)
	get_viewport().size_changed.connect(_queue_world_resolution_update)
	_queue_world_resolution_update()
	
	world.control_message_changed.connect(_on_control_message)

func _on_control_message(message: String) -> void:
	build_status.text = message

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
