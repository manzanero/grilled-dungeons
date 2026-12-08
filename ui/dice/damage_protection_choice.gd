class_name DamageProtectionChoice
extends CanvasLayer
## One modal choice. Selection delivery is deferred and invalidated by cancellation.
signal about_to_popup()

var pending: bool = false
var options: Array[int] = []
var dialog_text: String = ""
var _callback: Callable
var _generation: int = 0
var _delivering: bool = false
var cards: Dictionary[int, ObjectCard] = {}

@onready var prompt: Label = %Prompt
@onready var items: HBoxContainer = %Items
@onready var receive_button: Button = %ReceiveDamageButton
@onready var details: ObjectDetails = $Details


func _ready() -> void:
	var indices: Array[int] = [ObjectCatalog.Objects.LUCK_PENDAT, ObjectCatalog.Objects.WITCH_DICE, ObjectCatalog.Objects.DRAGON_SONG]
	var names: Array[String] = ["UsePendantButton", "UseWitchDiceButton", "UseDragonSongButton"]
	for slot: int in range(indices.size()):
		var card: ObjectCard = items.get_child(slot) as ObjectCard
		card.initialize(indices[slot], false)
		card.activation_button.name = names[slot]
		card.activation_button.focus_mode = Control.FOCUS_ALL
		card.equipped.connect(_on_item_pressed)
		card.inspection_requested.connect(_inspect)
		cards[indices[slot]] = card
	receive_button.pressed.connect(decline)
	hide()


func bind_player(player: Player) -> void:
	details.bind_player(player)


func present(message: String, available: Array[int], callback: Callable) -> bool:
	if pending or available.is_empty() or not callback.is_valid():
		return false
	_generation += 1
	pending = true
	_delivering = false
	_callback = callback
	options.clear()
	for index: int in available:
		if cards.has(index) and index in Game.character.inventory and index not in options:
			options.append(index)
	if options.is_empty():
		cancel()
		return false
	dialog_text = message + "\n¿Quieres usar un objeto?"
	prompt.text = message
	for index: int in cards:
		var card: ObjectCard = cards[index]
		card.visible = index in options
		card.initialize(index, false)
		card.set_activation_locked(false)
	show()
	about_to_popup.emit()
	(cards[options[0]] as ObjectCard).activation_button.grab_focus()
	return true


func choose(index: int) -> void:
	if not pending or _delivering or get_tree().paused or details.visible:
		return
	if index != -1 and (index not in options or index not in Game.character.inventory):
		return
	_delivering = true
	hide()
	_deliver.call_deferred(index, _generation)


func decline() -> void:
	choose(-1)


func _on_item_pressed(index: int, _equipped: bool) -> void:
	(cards[index] as ObjectCard).activated = false
	choose(index)


func _inspect(index: int) -> void:
	if pending and not _delivering and index in options and not get_tree().paused:
		details.show_object(index)


func _deliver(index: int, generation: int) -> void:
	if not pending or generation != _generation:
		return
	# A restart confirmation may have paused the tree after the click.
	if get_tree().paused:
		_delivering = false
		show()
		return
	var callback: Callable = _callback
	cancel()
	if callback.is_valid():
		callback.call(index)


func cancel() -> void:
	_generation += 1
	pending = false
	_delivering = false
	options.clear()
	_callback = Callable()
	hide()
	if is_instance_valid(details):
		details.close_details()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and pending and event.is_action_pressed("ui_cancel") and not get_tree().paused:
		decline()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_generation += 1
	pending = false
	_callback = Callable()
