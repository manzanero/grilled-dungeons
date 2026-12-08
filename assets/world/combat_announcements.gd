class_name CombatAnnouncements
extends Node

signal announcement_started(kind: StringName, round_index: int)

const DURATION = 1.1
const RISE = 48.0

var world: World
var combat_label: Label
var assault_label: Label
var critical_label: Label
var draw_label: Label
var _queued_draw: int = -1
var active_label: Label
var current_round: int = -1
var age: float = 0.0
var _overlay: Control
var _pending: Array[int] = []
var _seen_generation: int = -1
var _base_alpha: Dictionary = {}
var _round_template: String = ""


func bind_world(owner_world: World) -> void:
	world = owner_world
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = world.get_node("CanvasLayer/Control") as Control
	combat_label = _overlay.get_node("CombatLabel") as Label
	assault_label = _overlay.get_node("AsaultLabel") as Label
	critical_label = _overlay.get_node("CriticLabel") as Label
	draw_label = _overlay.get_node("DrawLabel") as Label
	_round_template = assault_label.text
	for label: Label in [combat_label, assault_label, critical_label, draw_label]:
		_base_alpha[label] = label.modulate.a
		label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.z_index = 20
		label.hide()
	world.player.combat.changed.connect(_on_combat_changed)
	world.player.combat.round_requested.connect(_on_round_requested)
	world.player.combat.round_cancelled.connect(_on_round_cancelled)
	world.player.combat.critical_resolved.connect(_on_critical_resolved)
	world.player.combat.draw_resolved.connect(_on_draw_resolved)
	_on_combat_changed()


func _on_combat_changed() -> void:
	var encounter: CombatEncounter = world.player.combat
	if not encounter.active or world.player.is_dead or world.player.is_completed:
		if not _showing_final_critical(encounter):
			clear()
		return
	if encounter.generation != _seen_generation:
		clear()
		_seen_generation = encounter.generation
		_pending.append(0)
		_play_next()


func _on_round_requested() -> void:
	var encounter: CombatEncounter = world.player.combat
	if not encounter.active or not encounter.round_pending or world.player.is_dead or world.player.is_completed:
		return
	_pending.append(encounter.round_number + 1)
	_play_next()


func _on_round_cancelled() -> void:
	# A failed/cancelled roll must not leave an obsolete round waiting behind
	# the intro. Retrying it will emit a fresh round_requested with the same number.
	_pending.clear()
	if active_label == assault_label:
		_retire_active()


func _play_next() -> void:
	if active_label != null:
		return
	if _queued_draw >= 0:
		current_round = _queued_draw
		_queued_draw = -1
		_show_label(draw_label, &"draw")
		return
	if _pending.is_empty():
		return
	current_round = int(_pending.pop_front())
	if current_round > 0:
		assault_label.text = _round_template.replace("X", str(current_round)) if "X" in _round_template else "¡Asalto %d!" % current_round
	_show_label(combat_label if current_round == 0 else assault_label, &"combat" if current_round == 0 else &"round")


func _on_critical_resolved(round_index: int) -> void:
	# The result takes priority over an intro or round banner still on screen.
	_pending.clear()
	_retire_active()
	current_round = round_index
	_show_label(critical_label, &"critical")


func _on_draw_resolved(round_index: int) -> void:
	_pending.clear()
	_queued_draw = round_index
	# A critical can tie too. Let its banner finish before showing the draw.
	if active_label == critical_label and current_round == round_index:
		return
	_retire_active()
	_play_next()


func _showing_final_critical(encounter: CombatEncounter) -> bool:
	return active_label == critical_label and current_round == encounter.round_number and encounter.outcome in ["victory", "defeat"]


func _show_label(label: Label, kind: StringName) -> void:
	active_label = label
	age = 0.0
	active_label.modulate.a = float(_base_alpha[active_label])
	active_label.reset_size()
	_position_active()
	active_label.show()
	announcement_started.emit(kind, current_round)


func _position_active() -> void:
	if active_label == null:
		return
	# This overlay also hosts damage/healing numbers and has a DPI compensation
	# scale. Map the SubViewport center into its local space instead of changing it.
	var screen_center: Vector2 = world.get_viewport().get_visible_rect().get_center()
	var center: Vector2 = _overlay.get_global_transform_with_canvas().affine_inverse() * screen_center
	var progress: float = clampf(age / DURATION, 0.0, 1.0)
	active_label.position = center - active_label.size * 0.5 + Vector2(0.0, -RISE * progress)
	active_label.modulate.a = float(_base_alpha[active_label]) * (1.0 - clampf((progress - 0.45) / 0.55, 0.0, 1.0))


func _process(delta: float) -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.player):
		return
	var encounter: CombatEncounter = world.player.combat
	if not encounter.active or world.player.is_dead or world.player.is_completed:
		if not _showing_final_critical(encounter):
			clear()
			return
	if get_tree().paused:
		return
	if active_label == null:
		_play_next()
		return
	age += delta
	if age >= DURATION:
		_retire_active()
		_play_next()
	else:
		_position_active()


func _retire_active() -> void:
	if is_instance_valid(active_label):
		active_label.hide()
		active_label.modulate.a = float(_base_alpha[active_label])
	active_label = null
	current_round = -1
	age = 0.0


func clear() -> void:
	_pending.clear()
	_queued_draw = -1
	_retire_active()
	for label: Label in [combat_label, assault_label, critical_label, draw_label]:
		if is_instance_valid(label):
			label.hide()


func _exit_tree() -> void:
	clear()
