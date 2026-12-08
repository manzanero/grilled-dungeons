class_name CombatDiceSequence
extends Node

enum Phase { IDLE, PLAYER, ENEMY, CHOICE, LUCK, WITCH }
var luck: LuckPendant
var witch: WitchDice
var choice: DamageProtectionChoice
var phase: Phase = Phase.IDLE
var combat: CombatEncounter
var player_tray: DiceTray
var enemy_tray: DiceTray
var _player_values: Array[int] = []
var _enemy_values: Array[int] = []
var _generation: int = 0

var busy: bool:
	get:
		return phase != Phase.IDLE

func bind_encounter(encounter: CombatEncounter, blue: DiceTray, red: DiceTray) -> void:
	combat = encounter
	player_tray = blue
	enemy_tray = red
	combat.round_requested.connect(_start)
	combat.round_cancelled.connect(_on_cancelled)
	player_tray.result_ready.connect(_on_player_ready)
	enemy_tray.result_ready.connect(_on_enemy_ready)
	player_tray.roll_failed.connect(_on_failed)
	enemy_tray.roll_failed.connect(_on_failed)
	player_tray.roll_cancelled.connect(_on_cancelled)
	enemy_tray.roll_cancelled.connect(_on_cancelled)


func _start() -> void:
	if busy or not combat.active or not combat.round_pending:
		return
		
	_generation += 1
	_enemy_values.clear()
	phase = Phase.PLAYER
	
	# Clear the previous enemy result before starting the next blue roll.
	_player_values.clear()
	if not enemy_tray.prepare_dice(int(combat.enemy.dice)):
		cancel("No se pudo preparar la tirada enemiga. Avanza para repetir el asalto.")
		return
		
	var player_bonuses: Array[int] = [combat.player_bonus]
	var enemy_bonuses: Array[int] = [combat.enemy_bonus]
	if not player_tray.configure_result(DiceTray.ResultFormat.COMBAT, player_bonuses, PackedStringArray(["Bonus"])) or not enemy_tray.configure_result(DiceTray.ResultFormat.COMBAT, enemy_bonuses, PackedStringArray(["Bonus enemigo"])):
		cancel("No se pudieron preparar los bonos. Avanza para repetir el asalto.")
		return
		
	if not player_tray.configure_multipliers(2 if combat.war_cry_armed else 1, 2):
		cancel("No se pudieron preparar los multiplicadores de combate. Avanza para repetir el asalto.")
		return
	if not player_tray.request_roll(combat.player_dice_count, true):
		cancel("No se pudo iniciar la tirada. Avanza para repetir el asalto.")


func _on_player_ready(values: Array[int]) -> void:
	if phase != Phase.PLAYER or not combat.round_pending:
		return
	if not _valid_result(values, combat.player_dice_count):
		cancel("Resultado inválido de los dados del jugador. Avanza para repetir el asalto.")
		return
	_player_values = values.duplicate()
	phase = Phase.ENEMY
	combat.summary = "Asalto %d: tirando los dados de %s…" % [combat.round_number + 1, combat.enemy.name]
	combat.changed.emit()
	if not enemy_tray.request_roll(int(combat.enemy.dice)):
		cancel("No se pudo iniciar la tirada enemiga. Avanza para repetir el asalto.")


func _on_enemy_ready(values: Array[int]) -> void:
	if phase != Phase.ENEMY or not combat.round_pending:
		return
	if not _valid_result(values, int(combat.enemy.dice)):
		cancel("Resultado inválido de los dados del monstruo. Avanza para repetir el asalto.")
		return
	_enemy_values = values.duplicate()
	_offer_protection()


func _valid_result(values: Array[int], count: int) -> bool:
	if values.size() != count or values.is_empty():
		return false
	for value: int in values:
		if value < 1 or value > 6:
			return false
	return true


func _available_protection() -> Array[int]:
	var available: Array[int] = []
	if is_instance_valid(luck) and not combat.luck_used and ObjectCatalog.Objects.LUCK_PENDAT in Game.character.inventory:
		available.append(ObjectCatalog.Objects.LUCK_PENDAT)
	if is_instance_valid(witch) and ObjectCatalog.Objects.WITCH_DICE in Game.character.inventory and Game.spell_rejection_reason(ObjectCatalog.Objects.WITCH_DICE).is_empty():
		available.append(ObjectCatalog.Objects.WITCH_DICE)
	if ObjectCatalog.Objects.DRAGON_SONG in Game.character.inventory and Game.spell_rejection_reason(ObjectCatalog.Objects.DRAGON_SONG).is_empty():
		available.append(ObjectCatalog.Objects.DRAGON_SONG)
	return available


func _offer_protection() -> void:
	if phase == Phase.IDLE or not combat.active or not combat.round_pending:
		return
	var damage: int = combat.projected_damage_to_player(_player_values, _enemy_values)
	var available: Array[int] = _available_protection()
	if damage > 0 and not available.is_empty() and is_instance_valid(choice):
		phase = Phase.CHOICE
		var message: String = "Perderás %d de vida en este asalto.\nTus dados: %s · Monstruo: %s." % [damage, str(_player_values), str(_enemy_values)]
		if not choice.present(message, available, _on_protection_selected.bind(_generation)):
			cancel("No se pudo mostrar la protección. Avanza para repetir el asalto.")
		return
	_finish_round(_player_values.duplicate(), _enemy_values.duplicate())


func _on_protection_selected(index: int, generation: int) -> void:
	if generation != _generation or phase != Phase.CHOICE or not combat.active or not combat.round_pending:
		return
	if index == -1:
		_finish_round(_player_values.duplicate(), _enemy_values.duplicate())
		return
	var damage: int = combat.projected_damage_to_player(_player_values, _enemy_values)
	if index not in _available_protection() or damage <= 0:
		_offer_protection()
		return
	if index == ObjectCatalog.Objects.LUCK_PENDAT:
		phase = Phase.LUCK
		if luck.offer("combat", _player_values, "Perderás %d de vida en este asalto." % damage, _on_luck_ready.bind(_generation), _spend_luck, false):
			luck.accept()
		else:
			_offer_protection()
	elif index == ObjectCatalog.Objects.WITCH_DICE:
		phase = Phase.WITCH
		if witch.offer(_enemy_values, damage, _on_witch_ready.bind(_generation)):
			witch.accept()
		else:
			_offer_protection()
	elif index == ObjectCatalog.Objects.DRAGON_SONG:
		if Game.remove_object(ObjectCatalog.Objects.DRAGON_SONG):
			Game.events.action_sound_requested.emit(&"magic")
			Log.info(Log.paint("Usas la Canción del dragón: bloqueas %d de daño de este asalto. Se consume." % damage, Log.GOLD))
			_finish_round(_player_values.duplicate(), _enemy_values.duplicate(), true)
		else:
			_offer_protection()


func _on_luck_ready(values: Array[int], generation: int) -> void:
	if generation != _generation or phase != Phase.LUCK or not combat.round_pending:
		return
	_player_values = values.duplicate()
	_offer_protection()


func _on_witch_ready(values: Array[int], generation: int) -> void:
	if generation != _generation or phase != Phase.WITCH or not combat.round_pending:
		return
	_enemy_values = values.duplicate()
	_offer_protection()


func _spend_luck() -> void:
	combat.luck_used = true


func _finish_round(blue_values: Array[int], values: Array[int], prevent_damage: bool = false) -> void:
	if phase == Phase.IDLE or not combat.round_pending:
		return
	_generation += 1
	_player_values.clear()
	_enemy_values.clear()
	if is_instance_valid(choice):
		choice.cancel()
	# Resolution can synchronously hide the enemy tray or finish the dungeon.
	# Release the sequence first, so those UI updates cannot cancel a resolved round.
	phase = Phase.IDLE
	combat.complete_round(blue_values, values, prevent_damage)


func _on_failed(reason: String) -> void:
	cancel("Tirada interrumpida: %s Avanza para repetir el asalto." % reason)


func _on_cancelled() -> void:
	cancel()


func cancel(message: String = "Tirada cancelada. Avanza para repetir el asalto.") -> void:
	if not busy:
		return
	_generation += 1
	phase = Phase.IDLE
	_player_values.clear()
	_enemy_values.clear()
	if is_instance_valid(choice):
		choice.cancel()
	if is_instance_valid(luck) and luck.context == "combat":
		luck.cancel()
	if is_instance_valid(witch):
		witch.cancel()
	# Set IDLE before cancelling either tray: cancellation signals are synchronous.
	player_tray.cancel_roll()
	enemy_tray.cancel_roll()
	combat.cancel_round(message)


func _exit_tree() -> void:
	# Child viewports/dice and World may already have left the tree.
	# Teardown must not rebuild dice or emit gameplay/UI signals.
	_generation += 1
	phase = Phase.IDLE
	_player_values.clear()
	_enemy_values.clear()
	if is_instance_valid(combat):
		combat.round_pending = false
