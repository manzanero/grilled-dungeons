class_name MainMenu
extends Control

const NEW_GAME_SCENE: PackedScene = preload("res://ui/new_game/new_game.tscn")
const CHECKPOINT_PICKER: PackedScene = preload("res://ui/dungeon_ui/checkpoint_picker.tscn")

var checkpoint_store: DungeonCheckpoint = DungeonCheckpoint.new()
var _picker: CheckpointPicker
var _starting: bool = false
@onready var continue_button: Button = %Continue
@onready var load_button: Button = %LoadGame

@onready var new_game_button: Button = %NewGame
@onready var credits_panel: PanelContainer = %CreditsPanel
@onready var status_label: Label = %Status


func _ready() -> void:
	%Exit.visible = not OS.has_feature("web")
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	music.play_menu()
	_picker = CHECKPOINT_PICKER.instantiate() as CheckpointPicker
	add_child(_picker)
	_picker.slot_selected.connect(_load_slot)
	continue_button.pressed.connect(_load_slot.bind(DungeonCheckpoint.AUTO))
	load_button.pressed.connect(_show_load_slots)
	_refresh_checkpoints()
	if not DungeonCheckpoint.can_persist():
		status_label.text = "El navegador no permite guardar partidas de forma persistente."
		status_label.show()
	var preferred: Button = continue_button if not continue_button.disabled else new_game_button
	preferred.grab_focus()


func _refresh_checkpoints() -> void:
	continue_button.disabled = checkpoint_store.read_slot(DungeonCheckpoint.AUTO).is_empty()
	load_button.disabled = true
	for slot: int in range(1, DungeonCheckpoint.SLOT_COUNT + 1):
		if not checkpoint_store.read_slot(slot).is_empty():
			load_button.disabled = false
			break


func _show_load_slots() -> void:
	if not _starting:
		_picker.show_slots(checkpoint_store, false)


func _load_slot(slot: int) -> void:
	if _starting:
		return
	_starting = true
	_picker.hide()
	_enter_checkpoint.call_deferred(slot)


func _enter_checkpoint(slot: int) -> void:
	var error: Error = DungeonCheckpoint.enter(get_tree(), checkpoint_store.read_slot(slot))
	if error != OK:
		_starting = false
		_refresh_checkpoints()
		status_label.text = "No se pudo cargar el inicio de la mazmorra."
		status_label.show()


func _on_new_game_pressed() -> void:
	if _starting:
		return
	_starting = true
	new_game_button.disabled = true
	status_label.text = "Preparando nueva partida…"
	_start_new_game.call_deferred()


func _start_new_game() -> void:
	var error: Error = get_tree().change_scene_to_packed(NEW_GAME_SCENE)
	if error != OK:
		_starting = false
		new_game_button.disabled = false
		status_label.text = "No se pudo cargar la partida."
		push_error("No se pudo abrir NewGame: %s" % error_string(error))


func _on_credits_pressed() -> void:
	$Center.hide()
	credits_panel.show()
	%CloseCredits.grab_focus()


func _on_close_credits_pressed() -> void:
	credits_panel.hide()
	$Center.show()
	%Credits.grab_focus()


func _on_exit_pressed() -> void:
	get_tree().quit()
