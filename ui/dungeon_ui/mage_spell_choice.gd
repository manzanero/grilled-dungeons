class_name MageSpellChoice
extends CanvasLayer
## Mandatory initial choice; options belong to the dungeon attempt, not the panel.

var player: Player
var pending: bool = false
var options: Array[int] = []
var _owns_pause: bool = false
var _waiting_to_start: bool = false
var _committing: bool = false
var _reported_full: bool = false

@onready var prompt: Label = %Prompt
@onready var slots: HBoxContainer = %Slots
@onready var details: ArchetypeAbilityDetails = $Details


func _ready() -> void:
	for slot_index: int in range(3):
		var slot: VBoxContainer = slots.get_child(slot_index) as VBoxContainer
		var card: ObjectCard = slot.get_node("Card") as ObjectCard
		card.equipped.connect(_on_card_pressed)
		card.inspection_requested.connect(inspect)
		card.activation_button.focus_mode = Control.FOCUS_ALL
	hide()


func bind_player(new_player: Player) -> void:
	player = new_player


func start() -> void:
	if pending:
		show()
		return
	if not is_instance_valid(player) or int(Game.character.get("archetype", -1)) != 8 or bool(Game.character.get("mage_spell_chosen", false)) or player.is_dead or player.is_completed:
		_waiting_to_start = false
		return
	if get_tree().paused or not player.is_at_room_center():
		_waiting_to_start = true
		return
	options.assign(Game.character.get("mage_spell_options", []))
	if options.is_empty():
		var candidates: Array[int] = Game.mage_spell_candidates()
		candidates.shuffle()
		for index: int in range(mini(3, candidates.size())):
			options.append(candidates[index])
		Game.character["mage_spell_options"] = options.duplicate()
	var available: bool = false
	for index: int in options:
		if not Game.has_object(index):
			available = true
	if not available:
		Game.character["mage_spell_chosen"] = true
		_waiting_to_start = false
		Log.info(Log.paint("Mago: no quedan hechizos que no tengas ya. No se añade ningún duplicado.", Log.GOLD))
		return
	if Game.character.inventory.size() >= Game.INVENTORY_CAPACITY:
		_wait_for_space()
		return
	_waiting_to_start = false
	pending = true
	_owns_pause = true
	get_tree().paused = true
	prompt.text = "Elige uno de estos hechizos para tu inventario."
	_refresh_slots()
	show()


func _refresh_slots() -> void:
	for slot_index: int in range(3):
		var slot: VBoxContainer = slots.get_child(slot_index) as VBoxContainer
		slot.visible = slot_index < options.size()
		if not slot.visible:
			continue
		var index: int = options[slot_index]
		var card: ObjectCard = slot.get_node("Card") as ObjectCard
		card.initialize(index, false)


func _choose_slot(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < options.size():
		choose(options[slot_index])


func _on_card_pressed(index: int, _equipped: bool) -> void:
	for slot: Node in slots.get_children():
		(slot.get_node("Card") as ObjectCard).activated = false
	choose(index)


func choose(index: int) -> bool:
	if not pending or not _owns_pause or _committing or details.visible or bool(Game.character.get("mage_spell_chosen", false)) or int(Game.character.get("archetype", -1)) != 8:
		return false
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	if index not in options or definition == null or not definition.is_magic or Game.has_object(index):
		Log.reject(Log.paint("Elige un hechizo ofrecido que no tengas ya.", Log.GOLD))
		_refresh_slots()
		return false
	if Game.character.inventory.size() >= Game.INVENTORY_CAPACITY:
		_wait_for_space()
		return false
	_committing = true
	# Reentrant inventory observers see the committed token before receiving the item.
	Game.character["mage_spell_chosen"] = true
	if not Game.add_object(index):
		Game.character["mage_spell_chosen"] = false
		_committing = false
		return false
	pending = false
	_waiting_to_start = false
	hide()
	details.close_details()
	_release_pause()
	Log.info("Mago: eliges %s como hechizo inicial. Se añade al inventario sin lanzarlo." % Log.paint(definition.name, Log.GOLD))
	_committing = false
	return true


func inspect(index: int) -> void:
	if not pending or _committing or index not in options:
		return
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	details.show_ability(definition.name, definition.description, ObjectCatalog.get_texture(index))


func _wait_for_space() -> void:
	pending = false
	_waiting_to_start = true
	hide()
	details.close_details()
	_release_pause()
	if not _reported_full:
		_reported_full = true
		Log.info(Log.paint("Mago: libera un hueco en el inventario para elegir tu hechizo inicial. Se conservan las mismas opciones.", Log.GOLD))


func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _process(_delta: float) -> void:
	if _waiting_to_start and not get_tree().paused and Game.character.inventory.size() < Game.INVENTORY_CAPACITY:
		start()


func _unhandled_key_input(event: InputEvent) -> void:
	if pending and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	# Release only this modal's pause; never clear someone else's existing pause.
	_release_pause()
