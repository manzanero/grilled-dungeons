class_name MainMenu
extends Control

const NEW_GAME_SCENE: PackedScene = preload("res://assets/ui/new_game/new_game.tscn")

@onready var new_game_button: Button = %NewGame
@onready var credits_panel: PanelContainer = %CreditsPanel
@onready var status_label: Label = %Status


func _ready() -> void:
	new_game_button.grab_focus()


func _on_new_game_pressed() -> void:
	new_game_button.disabled = true
	status_label.text = "Preparando nueva partida…"
	_start_new_game.call_deferred()


func _start_new_game() -> void:
	var error: Error = get_tree().change_scene_to_packed(NEW_GAME_SCENE)
	if error != OK:
		new_game_button.disabled = false
		status_label.text = "No se pudo cargar la partida."
		push_error("No se pudo abrir NewGame: %s" % error_string(error))


func _on_credits_pressed() -> void:
	credits_panel.show()
	%CloseCredits.grab_focus()


func _on_close_credits_pressed() -> void:
	credits_panel.hide()
	%Credits.grab_focus()


func _on_exit_pressed() -> void:
	get_tree().quit()
