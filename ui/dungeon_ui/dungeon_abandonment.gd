class_name DungeonAbandonment
extends Node

signal continued()

const ITEM_CARD_SCENE: PackedScene = preload("res://ui/dungeon_ui/item_card/item_card.tscn")

enum Phase { IDLE, ROLLING, RETRY, LOSSES, CONTINUING }
var phase: Phase = Phase.IDLE
var completed: bool = false
var forced_by_pit: bool = false
var lost_objects: Array[int] = []
var die_result: int = 0
var _physics_override: bool = false

@onready var rolling: DungeonDialog = $Rolling
@onready var status: Label = $Rolling/Layer/Shade/Center/Frame/Panel/Margin/Content/Extra/Content/Status
@onready var tray: DiceTray = $Rolling/Layer/Shade/Center/Frame/Panel/Margin/Content/Extra/Content/DiceTray
@onready var losses: DungeonDialog = $Losses
@onready var losses_summary: Label = $Losses/Layer/Shade/Center/Frame/Panel/Margin/Content/Extra/Content/Summary
@onready var lost_cards: GridContainer = $Losses/Layer/Shade/Center/Frame/Panel/Margin/Content/Extra/Content/CardsCenter/LostCards
@onready var no_losses_label: Label = $Losses/Layer/Shade/Center/Frame/Panel/Margin/Content/Extra/Content/NoLosses


func _ready() -> void:
	rolling.get_ok_button().name = "RetryAbandonmentRollButton"
	losses.get_ok_button().name = "ContinueDungeonButton"
	rolling.confirmed.connect(_roll)
	losses.confirmed.connect(_continue)
	tray.result_ready.connect(_on_result)
	tray.roll_failed.connect(_on_failed)
	tray.roll_cancelled.connect(_on_cancelled)


func begin() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.RETRY
	if forced_by_pit:
		rolling.title = "Hoyo: retirada forzada"
		losses.title = "Hoyo: objetos perdidos"
	rolling.open()
	_roll()


func _roll() -> void:
	if phase != Phase.RETRY:
		return
	phase = Phase.ROLLING
	status.text = "Tirando 1d6 de objetos perdidos…"
	rolling.get_ok_button().text = "Tirando…"
	rolling.get_ok_button().disabled = true
	tray.cancel_roll()
	tray.configure_result(DiceTray.ResultFormat.RESULT)
	# The rest of the game stays paused. Only this ALWAYS-processing tray runs.
	_physics_override = true
	PhysicsServer3D.set_active(true)
	if not tray.request_roll(1):
		_on_failed("No se pudo iniciar la tirada.")


func _on_result(values: Array[int]) -> void:
	if phase != Phase.ROLLING:
		return
	if values.size() != 1 or values[0] < 1 or values[0] > 6:
		_on_failed("Resultado inválido.")
		return
	phase = Phase.LOSSES
	_stop_physics_override()
	die_result = values[0]
	var candidates: Array = Game.character.inventory.duplicate()
	candidates.shuffle()
	for index: int in range(mini(die_result, candidates.size())):
		var object_id: int = int(candidates[index])
		if Game.remove_object(object_id):
			lost_objects.append(object_id)
	completed = true
	var colored_names: PackedStringArray = []
	for object_id: int in lost_objects:
		var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(object_id)
		colored_names.append(Log.paint(definition.name, Log.GOLD))
	_render_lost_cards()
	Log.info("%s · %s · objetos perdidos: %s." % ["El hoyo te obliga a abandonar la mazmorra" if forced_by_pit else "Abandonas la mazmorra", Log.dice(values), ", ".join(colored_names) if not colored_names.is_empty() else Log.paint("ninguno", Log.MUTED)])
	rolling.hide()
	show_losses()


func _render_lost_cards() -> void:
	losses_summary.text = "Resultado de 1d6: %d\nObjetos perdidos: %d" % [die_result, lost_objects.size()]
	for child: Node in lost_cards.get_children():
		child.free()
	for object_id: int in lost_objects:
		var card: ObjectCard = ITEM_CARD_SCENE.instantiate() as ObjectCard
		card.inspection_only = true
		lost_cards.add_child(card)
		card.initialize(object_id)
		card.set_activation_locked(true)
	lost_cards.get_parent().visible = not lost_objects.is_empty()
	no_losses_label.visible = lost_objects.is_empty()


func _on_failed(reason: String) -> void:
	if phase != Phase.ROLLING:
		return
	phase = Phase.RETRY
	_stop_physics_override()
	tray.cancel_roll()
	status.text = reason + " Pulsa Reintentar."
	rolling.get_ok_button().text = "Reintentar"
	rolling.get_ok_button().disabled = false
	rolling.get_ok_button().grab_focus()


func _on_cancelled() -> void:
	_on_failed("Tirada interrumpida.")


func show_losses() -> void:
	if not completed:
		return
	phase = Phase.LOSSES
	losses.open()


func _continue() -> void:
	if phase != Phase.LOSSES or not completed:
		return
	phase = Phase.CONTINUING
	losses.hide()
	continued.emit()


func restart_character() -> Dictionary:
	var character: Dictionary = Game.character.duplicate(true)
	character["max_health"] = maxi(1, int(character.max_health) - int(character.get("ring_health_bonus", 0)))
	character["health"] = int(character.max_health)
	character["has_ring"] = false
	character["ring_health_bonus"] = 0
	character["has_bear"] = false
	character["temp_bonus"] = 0
	character["temp_armor"] = 0
	return character


func _stop_physics_override() -> void:
	if _physics_override:
		_physics_override = false
		if is_inside_tree() and get_tree().paused:
			PhysicsServer3D.set_active(false)


func _exit_tree() -> void:
	_stop_physics_override()
