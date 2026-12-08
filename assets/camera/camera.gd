class_name Camera
extends Node3D

signal map_clicked(screen_position: Vector2)
signal map_deselected()

@export var level: Level
@export var target_cell: Cell
@export var focus_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var distance: float = 50.0
@export var min_distance: float = 6.0
@export var max_distance: float = 80.0
@export var zoom_step: float = 2.0
@export var orbit_sensitivity: float = 0.005
@export var follow_speed: float = 10.0

const STICK_ZOOM_STEPS_PER_SECOND = 12.0
const STICK_ORBIT_PIXELS = Vector2(70.0, -85.0)

var _stick_orbit: float = 0.0
var yaw: float = 0.0
var elevation: float = PI / 2.0
var _focus: Vector3 = Vector3.ZERO
var _pan_offset: Vector3 = Vector3.ZERO
var _is_panning: bool = false
var _pan_distance: float = 0.0
var _is_orbiting: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	camera.current = true
	_focus = _get_focus()
	_update_camera()


func _process(delta: float) -> void:
	var return_weight: float = 1.0 - exp(-maxf(follow_speed, 0.1) * delta)
	_focus = _focus.lerp(_get_focus(), return_weight)
	if not _is_orbiting:
		var target_yaw: float = -STICK_ORBIT_PIXELS.x * _stick_orbit * orbit_sensitivity
		var target_elevation: float = clampf(PI / 2.0 + STICK_ORBIT_PIXELS.y * absf(_stick_orbit) * orbit_sensitivity, deg_to_rad(25.0), PI / 2.0)
		yaw = wrapf(lerp_angle(yaw, target_yaw, return_weight), -PI, PI)
		elevation = lerpf(elevation, target_elevation, return_weight)
		if is_zero_approx(_stick_orbit) and absf(yaw) < 0.0001 and absf(elevation - PI / 2.0) < 0.0001:
			yaw = 0.0
			elevation = PI / 2.0
	_update_camera()


func _input(event: InputEvent) -> void:
	# Active drags own motion/releases before the GUI can consume them.
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and _is_panning:
			_is_panning = false
			_pan_offset = Vector3.ZERO
			if _pan_distance <= 5.0:
				map_deselected.emit()
		elif event.button_index == MOUSE_BUTTON_MIDDLE and _is_orbiting:
			# _process() blends back to the overhead orientation.
			_is_orbiting = false
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if _is_orbiting and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			yaw -= event.relative.x * orbit_sensitivity
			elevation = clampf(elevation + event.relative.y * orbit_sensitivity, deg_to_rad(25.0), PI / 2.0)
		elif _is_panning and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_pan_distance += event.relative.length()
			_pan_map(event.position, event.relative)
		else:
			return
		_update_camera()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# Only start a drag outside the GUI; regular controls keep their input.
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_is_panning = true
			_pan_distance = 0.0
		elif event.button_index == MOUSE_BUTTON_LEFT:
			map_clicked.emit(event.position)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_orbiting = true
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by_steps(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by_steps(1)
		else:
			return
		_update_camera()
		get_viewport().set_input_as_handled()


func apply_camera_stick(axes: Vector2, delta: float) -> void:
	_stick_orbit = axes.x
	if not is_zero_approx(axes.y):
		zoom_by_steps(axes.y * STICK_ZOOM_STEPS_PER_SECOND * delta)


func zoom_by_steps(steps: float) -> void:
	distance = clampf(distance + zoom_step * steps, min_distance, max_distance)


func _pan_map(screen_position: Vector2, relative: Vector2) -> void:
	# Intersect both pointer positions with the horizontal focus plane.
	# This keeps the map under the cursor regardless of zoom/orbit angle.
	var previous_origin: Vector3 = camera.project_ray_origin(screen_position - relative)
	var previous_ray: Vector3 = camera.project_ray_normal(screen_position - relative)
	var current_origin: Vector3 = camera.project_ray_origin(screen_position)
	var current_ray: Vector3 = camera.project_ray_normal(screen_position)
	if absf(previous_ray.y) < 0.0001 or absf(current_ray.y) < 0.0001:
		return
	var previous_depth: float = (_focus.y - previous_origin.y) / previous_ray.y
	var current_depth: float = (_focus.y - current_origin.y) / current_ray.y
	if previous_depth < 0.0 or current_depth < 0.0:
		return
	var shift: Vector3 = previous_origin + previous_ray * previous_depth - current_origin - current_ray * current_depth
	shift.y = 0.0
	_pan_offset += shift
	_focus += shift


func follow_cell(cell: Cell) -> void:
	target_cell = cell
	if is_instance_valid(level):
		level.current_cell = cell


func _get_focus() -> Vector3:
	var cell: Cell = target_cell
	if is_instance_valid(level) and is_instance_valid(level.current_cell):
		cell = level.current_cell
	if is_instance_valid(cell):
		return cell.global_transform * focus_offset + _pan_offset
	return global_position + _pan_offset


func _update_camera() -> void:
	var horizontal: float = distance * cos(elevation)
	camera.global_position = _focus + Vector3(sin(yaw) * horizontal, sin(elevation) * distance, cos(yaw) * horizontal)
	# A horizontal up vector remains valid at an exact 90-degree overhead view.
	# At yaw=0 the top of the screen is map north (-Z).
	var screen_up: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
	camera.look_at(_focus, screen_up)
