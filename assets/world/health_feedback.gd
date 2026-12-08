class_name HealthFeedback
extends Node

signal feedback_started(kind: StringName, amount: int, anchor: Node3D)

const BLOCK_SOUND = preload("res://resources/sounds/block.mp3")
const DAMAGE_SOUND = preload("res://resources/sounds/damage.mp3")
const INFLICT_SOUND = preload("res://resources/sounds/inflict.mp3")
const HEALING_SOUND = preload("res://resources/sounds/healing.mp3")
const DURATION = 1.0
const RISE = 34.0

class FloatingNumber:
	var label: Label
	var anchor: Node3D
	var screen_origin: Vector2
	var kind: StringName
	var amount: int = 0
	var lane: int = 0
	var age: float = 0.0

var world: World
var active: Array[FloatingNumber] = []
var sounds: Dictionary[StringName, AudioStreamPlayer] = {}
var blocked_label: Label
var damage_label: Label
var healing_label: Label
var _overlay: Control
var _serial: int = 0


func bind_world(owner_world: World) -> void:
	world = owner_world
	process_mode = Node.PROCESS_MODE_ALWAYS
	var canvas: CanvasLayer = world.get_node("CanvasLayer") as CanvasLayer
	canvas.custom_viewport = world.get_viewport()
	_overlay = world.get_node("CanvasLayer/Control") as Control
	damage_label = _overlay.get_node("DamageLabel") as Label
	healing_label = _overlay.get_node("HealingLabel") as Label
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blocked_label = _overlay.get_node("BlockedLabel") as Label
	for template: Label in [damage_label, healing_label, blocked_label]:
		template.hide()
		template.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prepare_label(template)
	_add_sound(&"damage", DAMAGE_SOUND)
	_add_sound(&"block", BLOCK_SOUND)
	_add_sound(&"inflict", INFLICT_SOUND)
	_add_sound(&"healing", HEALING_SOUND)
	world.player.combat.health_changed.connect(_on_health_changed)
	world.player.combat.enemy_damaged.connect(_on_melee_damage)
	world.ranged_attack.enemy_damaged.connect(_on_enemy_damage)


func _add_sound(kind: StringName, source: AudioStreamMP3) -> void:
	var sound: AudioStreamPlayer = AudioStreamPlayer.new()
	sound.name = String(kind).capitalize() + "Sound"
	sound.bus = PlayerPreferences.EFFECTS
	var sample_on_web: bool = OS.has_feature("web") and kind in [&"damage", &"inflict", &"block"] and source.can_be_sampled() and not source.loop
	if sample_on_web:
		# Register the shared one-shot asset on entry, not on the first hit.
		# Web Audio avoids stream underruns in the single-threaded export.
		if not AudioServer.is_stream_registered_as_sample(source):
			AudioServer.register_stream_as_sample(source)
		sound.stream = source
		sound.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	else:
		var stream: AudioStreamMP3 = source.duplicate() as AudioStreamMP3
		stream.loop = false
		sound.stream = stream
		sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	sound.max_polyphony = 8
	sound.volume_db = -10.0
	add_child(sound)
	sounds[kind] = sound


func set_display_scale(pixel_scale: Vector2) -> void:
	_overlay.scale = Vector2(maxf(pixel_scale.x, 0.001), maxf(pixel_scale.y, 0.001))
	for number: FloatingNumber in active:
		_position_number(number)


func _on_health_changed(delta: int) -> void:
	present(&"healing" if delta > 0 else &"damage", absi(delta), world.player)


func _on_melee_damage(amount: int) -> void:
	if is_instance_valid(world.player._encounter_cell):
		_on_enemy_damage(world.player._encounter_cell, amount)


func _on_enemy_damage(cell: Cell, amount: int) -> void:
	present(&"inflict", amount, cell)


func _prepare_label(label: Label) -> void:
	label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 10


func show_armor_block() -> void:
	present(&"block", 0, world.player)


func present(kind: StringName, amount: int, anchor: Node3D) -> void:
	if (amount <= 0 and kind != &"block") or not is_instance_valid(anchor) or not sounds.has(kind):
		return
	if get_tree().paused and not world.player.is_dead:
		return
	var template: Label = healing_label if kind == &"healing" else damage_label
	if kind == &"block":
		template = blocked_label
	var label: Label = template
	for number: FloatingNumber in active:
		if number.label == template:
			label = template.duplicate(0) as Label
			_serial += 1
			label.name = "FloatingNumber%d" % _serial
			_overlay.add_child(label)
			break
	_prepare_label(label)
	if kind != &"block":
		label.text = ("+" if kind == &"healing" else "−") + str(amount)
	label.modulate.a = 1.0
	label.reset_size()
	var number: FloatingNumber = FloatingNumber.new()
	number.label = label
	number.anchor = anchor
	# Snapshot the screen origin once: neither the actor nor the camera drags it.
	var camera: Camera3D = world.camera.camera
	var point: Vector3 = anchor.global_position + Vector3.UP * 1.3
	number.screen_origin = camera.unproject_position(point)
	label.visible = not camera.is_position_behind(point)
	number.kind = kind
	number.amount = amount
	var occupied: Array[int] = []
	for other: FloatingNumber in active:
		if is_instance_valid(other.anchor) and (other.anchor == anchor or other.anchor.global_position.distance_to(anchor.global_position) < 0.3):
			occupied.append(other.lane)
	while number.lane in occupied:
		number.lane += 1
	active.append(number)
	_position_number(number)
	sounds[kind].play()
	feedback_started.emit(kind, amount, anchor)


func _position_number(number: FloatingNumber) -> void:
	var local: Vector2 = _overlay.get_global_transform_with_canvas().affine_inverse() * number.screen_origin
	number.label.position = local - number.label.size * 0.5 + Vector2(0.0, -18.0 - number.lane * 15.0 - RISE * number.age / DURATION)
	number.label.modulate.a = 1.0 - clampf((number.age / DURATION - 0.45) / 0.55, 0.0, 1.0)


func _process(delta: float) -> void:
	if not is_instance_valid(world):
		return
	# Pause ordinary feedback with the game, but let the final death hit finish.
	var paused: bool = get_tree().paused and not world.player.is_dead
	for sound: AudioStreamPlayer in sounds.values():
		if sound.stream_paused != paused:
			sound.stream_paused = paused
	if paused:
		return
	for index: int in range(active.size() - 1, -1, -1):
		var number: FloatingNumber = active[index]
		number.age += delta
		if number.age >= DURATION:
			_retire(number)
			active.remove_at(index)
		else:
			_position_number(number)


func _retire(number: FloatingNumber) -> void:
	if not is_instance_valid(number.label):
		return
	if number.label in [damage_label, healing_label, blocked_label]:
		number.label.hide()
		number.label.modulate.a = 1.0
	else:
		number.label.free()


func clear() -> void:
	for number: FloatingNumber in active:
		_retire(number)
	active.clear()
	for sound: AudioStreamPlayer in sounds.values():
		sound.stop()


func _exit_tree() -> void:
	clear()
