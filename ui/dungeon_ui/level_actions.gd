class_name LevelActions
extends Node

const SESSION = preload("res://data/game_session.gd")
const MENU_PATH = "res://ui/main_menu/main_menu.tscn"
enum Action { NONE, RESTART, MENU }

const QA_SCENE = preload("res://ui/dungeon_ui/qa_dungeon_panel.tscn")
var qa_panel: QaDungeonPanel
var checkpoint_store: DungeonCheckpoint = DungeonCheckpoint.new()
var _entry_checkpoint: Dictionary = {}
var _saving_checkpoint: bool = false
var _selected_slot: int = 0

var world: World
var _guide: DungeonGuide
var _guide_targets: Dictionary[String, Control] = {}
var _dungeon_id: int = 1
var _dungeon_variant: int = 1
var _pending: Action = Action.NONE
var _owns_pause: bool = false
var _transitioning: bool = false
var _defeat_shown: bool = false
var _return_to_pause_menu: bool = false
var _previous_auto_accept_quit: bool = true
var _handles_close_requests: bool = false
var _quit_owns_pause: bool = false
var _quit_confirmed: bool = false

@onready var pause_menu: DungeonPauseMenu = $PauseMenu

@onready var confirmation: DungeonDialog = $Confirmation
@onready var checkpoint_picker: CheckpointPicker = $CheckpointPicker
@onready var checkpoint_confirmation: DungeonDialog = $CheckpointConfirmation
@onready var quit_confirmation: DungeonDialog = $QuitConfirmation
@onready var error_dialog: DungeonDialog = $Error
@onready var defeat: DungeonDialog = $Defeat
@onready var abandonment: DungeonAbandonment = $Abandonment


func _ready() -> void:
	pause_menu.close_requested.connect(_close_pause_menu)
	pause_menu.help_requested.connect(open_guide.bind(true))
	pause_menu.menu_requested.connect(_on_pause_menu_return)
	pause_menu.save_button.pressed.connect(_open_checkpoint_picker.bind(true))
	pause_menu.load_button.pressed.connect(_open_checkpoint_picker.bind(false))
	checkpoint_picker.canceled.connect(_close_checkpoint_picker)
	checkpoint_picker.slot_selected.connect(_select_checkpoint_slot)
	checkpoint_confirmation.confirmed.connect(_apply_checkpoint_slot)
	checkpoint_confirmation.canceled.connect(checkpoint_confirmation.hide)
	confirmation.confirmed.connect(_on_confirmed)
	confirmation.canceled.connect(_cancel)
	quit_confirmation.confirmed.connect(_confirm_quit)
	quit_confirmation.canceled.connect(_cancel_quit)
	error_dialog.confirmed.connect(_cancel)
	error_dialog.canceled.connect(_cancel)
	defeat.confirmed.connect(_on_defeat_menu)
	defeat.get_ok_button().name = "DefeatMenuButton"
	abandonment.continued.connect(_on_restart_continued)
	confirmation.get_ok_button().name = "ConfirmLeaveButton"
	confirmation.get_cancel_button().name = "CancelLeaveButton"


func initialize(new_world: World, player_tray: DiceTray = null, monster_tray: DiceTray = null) -> void:
	world = new_world
	_previous_auto_accept_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	_handles_close_requests = true
	if Game.qa_tools_enabled() and player_tray != null and monster_tray != null:
		qa_panel = QA_SCENE.instantiate() as QaDungeonPanel
		add_child(qa_panel)
		qa_panel.bind_game(world.player.combat, player_tray, monster_tray)
		pause_menu.qa_requested.connect(_open_qa_panel)
		qa_panel.closed.connect(_close_qa_panel)
	_dungeon_id = world.level.dungeon_id
	_dungeon_variant = world.level.dungeon_variant
	world.player.combat.finished.connect(_on_combat_finished)
	world.player.forced_retreat_requested.connect(force_pit_retreat)
	if world.player.is_dead:
		_show_defeat.call_deferred()


func bind_guide(guide: DungeonGuide, targets: Dictionary[String, Control]) -> void:
	_guide = guide
	_guide_targets = targets
	_guide.closed.connect(_release_pause)


func open_guide(from_pause: bool = false) -> bool:
	if _transitioning or not is_instance_valid(_guide) or _guide.visible or not is_instance_valid(world) or world.player.is_dead or world.player.is_completed:
		return false
	if from_pause:
		if not _owns_pause or not pause_menu.visible:
			return false
		pause_menu.hide()
	elif get_tree().paused:
		return false
	_owns_pause = true
	get_tree().paused = true
	_guide.start(_guide_targets)
	return true


func capture_checkpoint() -> void:
	if not _entry_checkpoint.is_empty():
		return
	_entry_checkpoint = DungeonCheckpoint.capture(_dungeon_id, _dungeon_variant)
	var error: Error = checkpoint_store.write_slot(DungeonCheckpoint.AUTO, _entry_checkpoint)
	if error != OK:
		var message: String = "El navegador no permite guardar partidas de forma persistente." if error == ERR_UNAVAILABLE else "No se pudo guardar automáticamente el inicio de la mazmorra."
		Log.reject(Log.paint(message, Log.GOLD))


func _open_checkpoint_picker(saving: bool) -> void:
	if not pause_menu.visible or not _owns_pause or _transitioning or _entry_checkpoint.is_empty():
		return
	_saving_checkpoint = saving
	pause_menu.hide()
	var notice: String = "Este navegador no permite guardar partidas de forma persistente." if saving and not DungeonCheckpoint.can_persist() else ""
	checkpoint_picker.show_slots(checkpoint_store, saving, notice)


func _close_checkpoint_picker() -> void:
	if _owns_pause and not _transitioning:
		pause_menu.open()
		var source: Button = pause_menu.save_button if _saving_checkpoint else pause_menu.load_button
		source.grab_focus()


func _select_checkpoint_slot(slot: int) -> void:
	if not checkpoint_picker.visible or checkpoint_confirmation.visible or _transitioning:
		return
	_selected_slot = slot
	var existing: Dictionary = checkpoint_store.read_slot(slot)
	if _saving_checkpoint and existing.is_empty():
		_apply_checkpoint_slot()
	elif not existing.is_empty():
		checkpoint_confirmation.title = "Sobrescribir ranura" if _saving_checkpoint else "Cargar partida"
		checkpoint_confirmation.dialog_text = "¿Reemplazar el guardado de la ranura %d?" % slot if _saving_checkpoint else "¿Cargar la ranura %d? Volverás al inicio de su mazmorra y perderás el progreso actual." % slot
		checkpoint_confirmation.ok_button_text = "Sobrescribir" if _saving_checkpoint else "Cargar"
		checkpoint_confirmation.open()


func _apply_checkpoint_slot() -> void:
	checkpoint_confirmation.hide()
	if _saving_checkpoint:
		var error: Error = checkpoint_store.write_slot(_selected_slot, _entry_checkpoint)
		var notice: String = "Inicio de la mazmorra guardado en la ranura %d." % _selected_slot if error == OK else "No se pudo guardar la partida: %s." % error_string(error)
		checkpoint_picker.show_slots(checkpoint_store, true, notice)
	else:
		_transitioning = true
		_load_checkpoint.call_deferred(_selected_slot)


func _load_checkpoint(slot: int) -> void:
	var error: Error = DungeonCheckpoint.enter(get_tree(), checkpoint_store.read_slot(slot))
	if error != OK:
		_transitioning = false
		checkpoint_picker.show_slots(checkpoint_store, false, "No se pudo cargar la partida: %s." % error_string(error))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _handles_close_requests:
		_request_quit()


func _request_quit() -> void:
	if quit_confirmation.visible or _quit_confirmed:
		return
	_quit_owns_pause = not get_tree().paused
	get_tree().paused = true
	quit_confirmation.open()


func _cancel_quit() -> void:
	if _quit_confirmed or not quit_confirmation.visible:
		return
	quit_confirmation.hide()
	_release_quit_pause()
	if defeat.visible:
		defeat.get_ok_button().grab_focus()


func _release_quit_pause() -> void:
	if _quit_owns_pause:
		_quit_owns_pause = false
		if not _owns_pause:
			get_tree().paused = false


func _confirm_quit() -> void:
	if not quit_confirmation.visible or _quit_confirmed:
		return
	_quit_confirmed = true
	get_tree().quit()


func _on_combat_finished(outcome: String) -> void:
	if outcome == "defeat" and not _defeat_shown:
		# Let the final visual hit land before the modal pauses and covers the fight.
		if not get_tree().paused and is_instance_valid(world.combat_impact) and world.combat_impact.is_animating():
			world.combat_impact.settled.connect(_show_defeat.call_deferred, CONNECT_ONE_SHOT)
		else:
			_show_defeat.call_deferred()


func _show_defeat() -> void:
	if _transitioning or not is_instance_valid(world) or not world.player.is_dead:
		return
	_defeat_shown = true
	if is_instance_valid(qa_panel):
		qa_panel.hide()
	_return_to_pause_menu = false
	pause_menu.hide()
	if is_instance_valid(_guide):
		_guide.hide()
	checkpoint_confirmation.hide()
	checkpoint_picker.hide()
	_pending = Action.NONE
	confirmation.hide()
	error_dialog.hide()
	_owns_pause = true
	get_tree().paused = true
	defeat.open()
	if quit_confirmation.visible:
		quit_confirmation.get_cancel_button().grab_focus()
	else:
		defeat.get_ok_button().grab_focus()


func _on_defeat_menu() -> void:
	if _transitioning or not _defeat_shown:
		return
	defeat.hide()
	_pending = Action.MENU
	_on_confirmed()


func _reject_dead_restart(action: Action) -> bool:
	if action != Action.RESTART or not is_instance_valid(world) or not world.player.is_dead:
		return false
	# Also reject callbacks queued before death, without reviving the character.
	_transitioning = false
	_show_defeat()
	return true


func force_pit_retreat() -> void:
	if _transitioning or _owns_pause or get_tree().paused or not is_instance_valid(world) or world.player.is_dead or world.player.is_completed:
		return
	_pending = Action.RESTART
	_return_to_pause_menu = false
	abandonment.forced_by_pit = true
	_owns_pause = true
	get_tree().paused = true
	# Finish dispatching the pit die before starting the separate physical loss die.
	_on_confirmed.call_deferred()


func request_leave() -> void:
	_request(Action.RESTART)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	# Leave Escape to every visible modal, even one layered over Pausa.
	for node: Node in get_tree().get_nodes_in_group(&"dungeon_modal"):
		var modal: DungeonModal = node as DungeonModal
		if modal.is_visible_in_tree() and modal.get_viewport() == get_viewport():
			return
	if pause_menu.visible:
		_close_pause_menu()
	elif not get_tree().paused:
		open_pause_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func open_pause_menu() -> void:
	if _transitioning or _owns_pause or get_tree().paused or not is_instance_valid(world) or world.player.is_dead or world.player.is_completed:
		return
	_owns_pause = true
	get_tree().paused = true
	pause_menu.save_button.disabled = _entry_checkpoint.is_empty()
	pause_menu.load_button.disabled = _entry_checkpoint.is_empty()
	pause_menu.open()


func _open_qa_panel() -> void:
	if not is_instance_valid(qa_panel) or not pause_menu.visible or not _owns_pause or _transitioning:
		return
	pause_menu.hide()
	if not qa_panel.open_panel():
		pause_menu.show()


func _close_qa_panel() -> void:
	if _owns_pause and not _transitioning:
		pause_menu.open()


func _close_pause_menu() -> void:
	if not pause_menu.visible or not _owns_pause or _transitioning:
		return
	pause_menu.hide()
	_return_to_pause_menu = false
	_release_pause()


func _on_pause_menu_return() -> void:
	if not pause_menu.visible or not _owns_pause or _transitioning:
		return
	pause_menu.hide()
	_return_to_pause_menu = true
	# Transfer the same pause to the confirmation without resuming physics.
	_show_confirmation(Action.MENU)


func _request(action: Action) -> void:
	if _transitioning or _owns_pause or get_tree().paused or not is_instance_valid(world) or world.player.is_completed:
		return
	_show_confirmation(action)


func _show_confirmation(action: Action) -> void:
	if is_instance_valid(world) and world.player.is_dead:
		_show_defeat()
		return
	_pending = action
	if action == Action.RESTART:
		confirmation.title = "Abandonar la mazmorra"
		confirmation.dialog_text = "¿Abandonar y volver a empezar esta mazmorra?\nPerderás 1d6 objetos aleatorios del inventario, incluidos los equipados.\nSi tienes menos objetos, perderás solo los disponibles.\nRecuperarás tu salud y conservarás los objetos restantes."
		confirmation.ok_button_text = "Abandonar"
	else:
		confirmation.title = "Volver al menú"
		confirmation.dialog_text = "¿Volver al menú principal?\nSe perderá el progreso de esta mazmorra."
		confirmation.ok_button_text = "Volver al menú"
	_owns_pause = true
	get_tree().paused = true
	confirmation.open()
	confirmation.get_cancel_button().grab_focus()


func _cancel() -> void:
	if is_instance_valid(abandonment) and abandonment.completed and not world.player.is_dead:
		error_dialog.hide()
		_transitioning = true
		_pending = Action.RESTART
		_owns_pause = true
		get_tree().paused = true
		abandonment.show_losses()
		return
	_pending = Action.NONE
	confirmation.hide()
	error_dialog.hide()
	if _return_to_pause_menu and not _transitioning and is_instance_valid(world) and not world.player.is_dead:
		_return_to_pause_menu = false
		pause_menu.open()
		return
	_return_to_pause_menu = false
	_release_pause()
	if _defeat_shown and not _transitioning:
		_show_defeat()


func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _on_confirmed() -> void:
	if _reject_dead_restart(_pending):
		return
	if _pending == Action.NONE or _transitioning:
		return
	var action: Action = _pending
	_transitioning = true
	# Discard the pending physical roll before unpausing or deferring the transition.
	world.player.magic_ring.cancel()
	world.player.invisibility_cloak.cancel()
	world.player.health_potion.cancel()
	world.ranged_attack.cancel()
	world.player.combat.cancel_round()
	world.player.cancel_chest_roll()
	world.player.cancel_trap_roll()
	world.construction.cancel_pending_roll()
	if action == Action.RESTART:
		confirmation.hide()
		abandonment.begin()
		return
	_cancel()
	_perform_action.call_deferred(action)


func _on_restart_continued() -> void:
	if _reject_dead_restart(Action.RESTART):
		return
	if not abandonment.completed:
		return
	_pending = Action.NONE
	# Keep the old world frozen until its _exit_tree releases our pause.
	_perform_action.call_deferred(Action.RESTART)


func _perform_action(action: Action) -> void:
	if _reject_dead_restart(action):
		return
	var previous_character: Dictionary = SESSION.character
	var previous_dungeon_id: int = SESSION.dungeon_id
	var previous_dungeon_variant: int = SESSION.dungeon_variant
	var error: Error = OK
	if action == Action.RESTART:
		if not abandonment.completed:
			return
		SESSION.character = abandonment.restart_character()
		SESSION.dungeon_id = _dungeon_id
		SESSION.dungeon_variant = _dungeon_variant
		error = get_tree().reload_current_scene()
	else:
		error = get_tree().change_scene_to_file(MENU_PATH)
	if error != OK:
		SESSION.character = previous_character
		SESSION.dungeon_id = previous_dungeon_id
		SESSION.dungeon_variant = previous_dungeon_variant
		_transitioning = false
		error_dialog.dialog_text = "No se pudo cambiar de pantalla: %s" % error_string(error)
		_owns_pause = true
		get_tree().paused = true
		error_dialog.open()
		push_error(error_dialog.dialog_text)


func _exit_tree() -> void:
	if _handles_close_requests:
		get_tree().auto_accept_quit = _previous_auto_accept_quit
		_handles_close_requests = false
	_release_quit_pause()
	# Never leave a different scene paused if this controller is removed.
	_release_pause()
