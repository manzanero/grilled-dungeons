class_name CombatEncounter
extends Node

signal changed()
signal finished(outcome: String)
signal round_requested()
signal round_cancelled()
signal critical_resolved(round_index: int)
signal draw_resolved(round_index: int)
signal melee_impact(player_attacks: bool, lethal: bool, blocked: bool)
signal health_changed(delta: int)
signal enemy_damaged(amount: int)

var round_pending: bool = false
var opening_shot_used: bool = false
var opening_shot_pending: bool = false
var healing_roll_pending: bool = false
var cloak_roll_pending: bool = false
var luck_used: bool = false
# Capture before changed/finished observers restore borrowed ranged equipment.
var shield_active_on_victory: bool = false
var sword_active_on_victory: bool = false
var fury_active: bool = false
var war_cry_armed: bool = false
var player_bonus: int:
	get:
		return int(Game.character.base_bonus) + int(Game.character.bonus) + (4 if fury_active else 0)
var strength_dice: int = 0
var player_dice_count: int:
	get:
		return 2 + strength_dice + (1 if Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR) else 0)
# The player may prevent a final defeat with equipped resurrection equipment.
var defeat_rescue: Callable

var enemy: MonsterCatalog.MonsterDefinition
var enemy_health: int = 0
var dragon_scent_active: bool = false
var enemy_bonus: int:
	get:
		return 0 if dragon_scent_active else (enemy.bonus if enemy != null else 0)
var active: bool = false
var generation: int = 0
var round_number: int = 0
var outcome: String = ""
var summary: String = "Explora la mazmorra y encuentra el anillo."
var roll_summary: String = ""
var last_round: Dictionary = {}

var qa_immortal: bool = false

var health: int:
	set(value):
		if qa_immortal and Game.qa_tools_enabled() and health > 0:
			value = maxi(1, value)
		var before: int = maxi(0, int(Game.character.get("health", 0)))
		Game.character.health = value
		var delta: int = maxi(0, value) - before
		if delta != 0:
			health_changed.emit(delta)
	get: 
		return int(Game.character.get("health", 0))


func begin(definition: MonsterCatalog.MonsterDefinition, initial_health: int = -1, ranged_opening_used: bool = false) -> void:
	if active or health <= 0 or definition == null:
		return
		
	generation += 1
	opening_shot_used = ranged_opening_used
	opening_shot_pending = false
	enemy = definition
	war_cry_armed = false
	fury_active = false
	dragon_scent_active = false
	enemy_health = enemy.max_health if initial_health < 0 else clampi(initial_health, 0, enemy.max_health)
	active = true
	round_number = 0
	luck_used = false
	shield_active_on_victory = false
	sword_active_on_victory = false
	strength_dice = 0
	outcome = ""
	last_round = {}
	roll_summary = ""
	summary = "¡%s! Avanza otra vez para combatir o retrocede para escapar." % enemy.name
	Log.info("Combate contra %s · salud %s." % [Log.paint(enemy.name, Log.GOLD), Log.paint(str(enemy_health), Log.RED)])
	changed.emit()
	if enemy_health <= 0:
		_end("victory", "¡%s derrotado por el ataque a distancia!" % enemy.name)


func fight_round() -> void:
	if not active or health <= 0 or round_pending or healing_roll_pending or cloak_roll_pending or opening_shot_pending:
		return
		
	round_pending = true
	roll_summary = ""
	summary = "Asalto %d: tirando tus %dd6…" % [round_number + 1, player_dice_count]
	changed.emit()
	round_requested.emit()


func complete_round(player_dice: Array[int], monster_dice: Array[int], prevent_damage: bool = false) -> void:
	if not round_pending:
		return
		
	round_pending = false
	resolve_round(player_dice, monster_dice, prevent_damage)


func cancel_round(message: String = "Tirada cancelada. Avanza para repetir el asalto.") -> void:
	if not round_pending:
		return
		
	round_pending = false
	summary = message
	roll_summary = ""
	Log.info(Log.paint(message, Log.GOLD))
	round_cancelled.emit()
	changed.emit()


func resolve_opening_shot(damage: int, object_index: int, values: Array[int], damage_bonus: int = 0, ability_name: String = "") -> bool:
	if not active or not opening_shot_pending or opening_shot_used or round_number != 0 or round_pending or health <= 0 or get_tree().paused:
		return false
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(object_index)
	if ability_name.is_empty() and definition == null:
		return false
	var attack_name: String = ability_name if not ability_name.is_empty() else definition.name
	opening_shot_used = true
	var actual_damage: int = mini(enemy_health, maxi(0, damage))
	enemy_health -= actual_damage
	if ability_name.is_empty() and definition.consumable:
		Game.remove_object(object_index)
	opening_shot_pending = false
	if actual_damage > 0:
		enemy_damaged.emit(actual_damage)
	summary = "%s: disparo inicial, %d de daño a %s (%d/%d)." % [attack_name, actual_damage, enemy.name, enemy_health, enemy.max_health]
	var damage_expression: String = Log.dice(values)
	if damage_bonus != 0:
		damage_expression += " + " + Log.paint(str(damage_bonus), Log.GOLD)
	Log.info("%s · disparo inicial · %s = %s de daño a %s." % [Log.paint(attack_name, Log.GOLD), damage_expression, Log.paint(str(damage), Log.GREEN), Log.paint(enemy.name, Log.RED)])
	if enemy_health <= 0:
		_end("victory", "¡%s derrotado por %s!" % [enemy.name, attack_name])
	else:
		changed.emit()
	return true


func resolve_brewer_fury() -> bool:
	if not active or health <= 0 or enemy == null or enemy_health <= 0 or round_pending or healing_roll_pending or cloak_roll_pending or opening_shot_pending or get_tree().paused:
		return false
	if int(Game.character.get("archetype", -1)) != 2 or bool(Game.character.get("brewer_fury_used", false)) or enemy.texture_path == str(MonsterCatalog.types[0][4]):
		return false
	# Not the Fury potion: spend the dungeon ability before publishing damage.
	Game.character["brewer_fury_used"] = true
	var actual_damage: int = enemy_health
	enemy_health = 0
	enemy_damaged.emit(actual_damage)
	Log.info("%s: derrotas instantáneamente a %s, sin dados. Uso gastado en esta mazmorra." % [Log.paint("Furia del Cervecero", Log.GOLD), Log.paint(enemy.name, Log.RED)])
	_end("victory", "Furia del Cervecero: ¡%s derrotado! Uso gastado en esta mazmorra." % enemy.name)
	return true


static func is_critical(values: Array[int]) -> bool:
	if values.size() < 2:
		return false
	for value: int in values:
		if value < 1 or value > 6 or value != values[0]:
			return false
	return true


func player_roll_multiplier(values: Array[int]) -> int:
	return (2 if war_cry_armed else 1) * (2 if is_critical(values) else 1)


func player_combat_total(values: Array[int]) -> int:
	var dice_sum: int = 0
	for value: int in values:
		dice_sum += value
	return dice_sum * player_roll_multiplier(values) + player_bonus


func projected_damage_to_player(player_dice: Array[int], monster_dice: Array[int]) -> int:
	var player_total: int = player_combat_total(player_dice)
	var monster_total: int = enemy_bonus
	for value: int in monster_dice:
		monster_total += value
	return maxi(0, monster_total - player_total - Game.total_armor() - int(Game.character.get("shield", 0)))


func resolve_round(player_dice: Array[int], monster_dice: Array[int], prevent_damage: bool = false) -> void:
	if not active or health <= 0 or round_pending or healing_roll_pending or cloak_roll_pending or opening_shot_pending:
		return
		
	var player_roll: int = 0
	for value: int in player_dice:
		player_roll += value
		
	var bonus: int = player_bonus
	var armor: int = Game.total_armor()
	var protection: int = armor + int(Game.character.get("shield", 0))
	var critical: bool = is_critical(player_dice)
	var used_war_cry: bool = war_cry_armed
	var dice_multiplier: int = player_roll_multiplier(player_dice)
	var player_total: int = player_roll * dice_multiplier + bonus
		
	var monster_roll: int = 0
	for value: int in monster_dice:
		monster_roll += value
	var monster_total: int = monster_roll + enemy_bonus
	
	var damage_to_monster: int = maxi(0, player_total - monster_total)
	var threatened_damage: int = projected_damage_to_player(player_dice, monster_dice)
	var prevented_damage: int = threatened_damage if prevent_damage else 0
	var damage_to_player: int = 0 if prevent_damage else threatened_damage
	# Spend the prepared effect only after calculating this resolved round.
	# Cancelled/failed rolls never reach here and retain it for retry.
	war_cry_armed = false
	var poison_damage: int = 0
	if damage_to_monster > 0 and ObjectCatalog.Objects.STING_SWORD in Game.character.inventory and (int(Game.character.equipment.get("hand_1", -1)) == ObjectCatalog.Objects.STING_SWORD or int(Game.character.equipment.get("hand_2", -1)) == ObjectCatalog.Objects.STING_SWORD):
		poison_damage = 1
		damage_to_monster += poison_damage
	
	var actual_enemy_damage: int = mini(enemy_health, damage_to_monster)
	var actual_player_damage: int = mini(health, damage_to_player)
	if actual_enemy_damage > 0:
		melee_impact.emit(true, actual_enemy_damage == enemy_health, false)
	elif actual_player_damage > 0:
		melee_impact.emit(false, actual_player_damage == health, false)
	elif monster_total > player_total and monster_total - player_total <= armor:
		melee_impact.emit(false, false, true)
	enemy_health = maxi(0, enemy_health - damage_to_monster)
	if actual_enemy_damage > 0:
		enemy_damaged.emit(actual_enemy_damage)
	health = maxi(0, health - damage_to_player)
	round_number += 1
	last_round = {
		"player_dice": player_dice.duplicate(),
		"monster_dice": monster_dice.duplicate(),
		"player_bonus": bonus,
		"player_roll": player_roll,
		"critical": critical,
		"war_cry": used_war_cry,
		"dice_multiplier": dice_multiplier,
		"player_total": player_total, 
		"monster_total": monster_total,
		"enemy_bonus": enemy_bonus,
		"damage_to_monster": damage_to_monster,
		"poison_damage": poison_damage, 
		"damage_to_player": damage_to_player,
		"prevented_damage": prevented_damage,
		"protection": protection
	}
	var multiplier_text: String = " × %d" % dice_multiplier if dice_multiplier > 1 else ""
	roll_summary = "Tú: %s%s + Bonus %d = %d\n%s: %s + %d = %d" % [
		str(player_dice), multiplier_text, bonus, player_total, enemy.name, str(monster_dice), enemy_bonus, monster_total]
	
	var dice_expression: String = Log.dice(player_dice)
	if dice_multiplier > 1:
		dice_expression = "(%s)%s" % [dice_expression, Log.paint(multiplier_text, Log.BLUE)]
	Log.info("Asalto %d · Tú: %s + %s = %s · %s: %s + %s = %s." % [round_number, dice_expression, Log.paint(str(bonus), Log.BLUE), Log.paint(str(player_total), Log.BLUE), Log.paint(enemy.name, Log.RED), Log.dice(monster_dice, Log.RED), Log.paint(str(enemy_bonus), Log.RED), Log.paint(str(monster_total), Log.RED)])
	if player_total == monster_total:
		summary = "Asalto %d: empate. Nadie recibe daño." % round_number
	elif player_total > monster_total:
		summary = "Asalto %d: infliges %d de daño." % [round_number, damage_to_monster]
		if poison_damage > 0:
			summary += " Incluye 1 de veneno de la Espada aguijón."
		Game.events.enemy_stats_changed.emit()
	else:
		summary = "Asalto %d: la Canción del dragón bloquea %d de daño." % [round_number, prevented_damage] if prevented_damage > 0 else "Asalto %d: recibes %d de daño (protección: %d)." % [round_number, damage_to_player, protection]
		Game.events.stats_changed.emit()
	
	if critical:
		summary = "¡Ataque crítico! " + summary
	if used_war_cry:
		summary = "¡Grito de guerra! " + summary
	Log.info(Log.paint(summary, Log.RED if damage_to_player > 0 else Log.GREEN if damage_to_monster > 0 else Log.GOLD))
	if critical:
		critical_resolved.emit(round_number)
	if player_total == monster_total:
		draw_resolved.emit(round_number)
	if health <= 0:
		_end("defeat", "%s Has muerto. Fin de la partida." % summary)
	elif enemy_health <= 0:
		_end("victory", "%s ¡%s derrotado!" % [summary, enemy.name])
	else:
		changed.emit()
		
	


func qa_set_health(value: int) -> void:
	if not Game.qa_tools_enabled() or health <= 0:
		return
	var before: int = health
	health = clampi(value, 0, int(Game.character.max_health))
	if health == before:
		return
	Game.events.stats_changed.emit()
	if health <= 0:
		_end("defeat", "Sin salud. Fin de la partida.")


func apply_environment_damage(damage: int, message: String, instant_death: bool = false) -> void:
	if active or health <= 0:
		return
		
	# Environmental damage bypasses armor/shield and does not retain a previous enemy.
	enemy = null
	enemy_health = 0
	last_round = {}
	roll_summary = ""
	outcome = ""
	health = 0 if instant_death else (health - damage)
	Game.events.stats_changed.emit()
	
	summary = message
	Log.info("%s Salud: %s." % [Log.paint(message, Log.RED if damage > 0 or instant_death else Log.GREEN), Log.paint(str(health), Log.RED if damage > 0 or instant_death else Log.GREEN)])
	if health <= 0:
		_end("defeat", message + " Has muerto.")
	else:
		changed.emit()
		


func escape() -> void:
	if not active or health <= 0 or round_pending or healing_roll_pending or cloak_roll_pending or opening_shot_pending or get_tree().paused:
		return
	var fairy_escape: bool = int(Game.character.get("archetype", -1)) == 9
	var protected_by_bear: bool = false
	if not fairy_escape:
		protected_by_bear = Game.release_bear("El Oso leal cubre tu retirada: evitas perder salud, pero se marcha.")
	if not fairy_escape and not protected_by_bear:
		health -= 1
		Game.events.stats_changed.emit()
	enemy_health = enemy.max_health
	if fairy_escape:
		_end("escape", "Hada: escapas volando sin perder salud ni sacrificar al Oso leal. %s recupera toda su salud." % enemy.name)
	elif health <= 0:
		_end("defeat", "Has muerto al escapar (−1 de salud).")
	else:
		_end("escape", "Escapas sin perder salud gracias al Oso leal. %s recupera toda su salud." % enemy.name if protected_by_bear else "Escapas: −1 de salud. %s recupera toda su salud." % enemy.name)


func disengage_with_cloak() -> bool:
	if not active or health <= 0 or round_pending or healing_roll_pending or cloak_roll_pending or opening_shot_pending or get_tree().paused:
		return false
	# Technical encounter cleanup only: never run victory/escape/death item effects.
	war_cry_armed = false
	active = false
	strength_dice = 0
	fury_active = false
	dragon_scent_active = false
	shield_active_on_victory = false
	sword_active_on_victory = false
	outcome = "vanished"
	summary = "%s se marcha con su tesoro. Sales del combate sin victoria ni huida." % enemy.name
	Log.info(Log.paint(summary, Log.GOLD))
	Game.events.stats_changed.emit()
	changed.emit()
	finished.emit("vanished")
	return true


func _end(result: String, message: String) -> void:
	war_cry_armed = false
	if result == "defeat":
		Game.release_bear("El Oso leal se marcha al morir, aunque las sandalias puedan rescatarte.")
	shield_active_on_victory = result == "victory" and ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.inventory and ObjectCatalog.Objects.MAGIC_SHIELD in Game.character.equipment.values()
	sword_active_on_victory = result == "victory" and ObjectCatalog.Objects.MAGIC_SWORD in Game.character.inventory and ObjectCatalog.Objects.MAGIC_SWORD in Game.character.equipment.values()
	# The final hit has already resolved. Clear before rescue/end observers run.
	strength_dice = 0
	dragon_scent_active = false
	var had_fury: bool = fury_active
	fury_active = false
	if had_fury:
		Game.events.stats_changed.emit()
	# Snapshot before a sandals rescue clears active. Environmental death does
	# not spend armor: it is not a combat, even if the item is currently worn.
	var spent_rusty_armor: bool = active and int(Game.character.equipment.get("armor", -1)) == ObjectCatalog.Objects.RUSTY_ARMOR
	if result == "defeat" and defeat_rescue.is_valid() and bool(defeat_rescue.call()):
		if spent_rusty_armor:
			Game.destroy_rusty_armor()
		changed.emit()
		finished.emit("rescued")
		return
	active = false
	outcome = result
	summary = message
	if spent_rusty_armor:
		Game.destroy_rusty_armor()
	if result == "victory":
		Log.info("%s %s." % [Log.paint("Victoria: derrotas a", Log.GREEN), Log.paint(enemy.name, Log.GOLD)])
	elif result == "defeat":
		Log.info(Log.paint("Has muerto. Fin de la partida.", Log.RED))
	elif result == "escape":
		Log.info(Log.paint(message, Log.GOLD))
	changed.emit()
	finished.emit(result)
