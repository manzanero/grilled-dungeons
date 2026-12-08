class_name CheckpointPicker
extends DungeonDialog

signal slot_selected(slot: int)

var _slots: Array[Button] = []
var _slot_list: VBoxContainer


func _ready() -> void:
	super._ready()
	_slot_list = _content.get_node("Extra") as VBoxContainer
	for slot: int in range(1, DungeonCheckpoint.SLOT_COUNT + 1):
		var button: Button = Button.new()
		button.name = "Slot%d" % slot
		button.custom_minimum_size.y = 48.0
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(slot_selected.emit.bind(slot))
		_slot_list.add_child(button)
		_slots.append(button)
	get_ok_button().hide()
	cancel_button_text = "Cancelar"
	canceled.connect(hide)


func show_slots(store: DungeonCheckpoint, saving: bool, notice: String = "") -> void:
	title = "Guardar partida" if saving else "Cargar partida"
	dialog_text = notice if not notice.is_empty() else ("Se guardará el inicio de la mazmorra, no el estado actual." if saving else "Elige una ranura para volver al inicio de su mazmorra.")
	var buttons: Array[Button] = []
	var first: Button = null
	for index: int in range(_slots.size()):
		var button: Button = _slots[index]
		var checkpoint: Dictionary = store.read_slot(index + 1)
		button.disabled = checkpoint.is_empty() and not saving
		var detail: String = "Vacía" if checkpoint.is_empty() else "Mazmorra %d · %s" % [checkpoint.level, checkpoint.character.name]
		button.text = "%d  |  %s" % [index + 1, detail]
		buttons.append(button)
		if first == null and not button.disabled:
			first = button
	_slot_list.show()
	buttons.append(get_cancel_button())
	super.open()
	open_modal(buttons, first if first != null else get_cancel_button())
