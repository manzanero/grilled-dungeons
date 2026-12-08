class_name Game
extends RefCounted


static var character: Dictionary = {}
# The active player owns the rule; a freed scene leaves an invalid callable.
static var equipment_change_guard: Callable = Callable()
static var combat_active_query: Callable = Callable()
static var show_first_game_guide: bool = false
static var dungeon_id: int = 1
static var dungeon_variant: int = 1
static var difficulty: int = 1
const DIFFICULTY_NAMES = ["Fácil", "Normal", "Difícil"]
const STRENGTH_BONUSES = [4, 2, 0]
const INVENTORY_CAPACITY = 8


static func qa_tools_enabled() -> bool:
	return true
	return OS.is_debug_build() or OS.has_feature("qa")


static func select_dungeon(level_id: int) -> bool:
	var variants: Array[int] = DungeonDefinition.variants_for_level(level_id)
	if variants.is_empty():
		return false
	dungeon_id = level_id
	dungeon_variant = variants.pick_random()
	return true


static func character_for_next_dungeon() -> Dictionary:
	var traveler: Dictionary = character.duplicate(true)
	var ring_bonus: int = int(traveler.get("ring_health_bonus", 0))
	traveler.max_health = maxi(1, int(traveler.max_health) - ring_bonus)
	traveler.health = clampi(int(traveler.health) - ring_bonus, 1, int(traveler.max_health))
	traveler.has_ring = false
	traveler.ring_health_bonus = 0
	traveler.temp_bonus = 0
	traveler.temp_armor = 0
	return traveler


class Events:
	signal enemy_stats_changed
	signal stats_changed
	signal inventory_changed
	signal equipment_changed
	signal log_added(level: int, message: String)
	signal action_sound_requested(kind: StringName)

static var events: Events = Events.new()


const ARCHETYPES = [
	["Cocinero gnomo", 7, "Habilidad pasiva: +1 al bono base de combate.", "Sartén"],
	["Tabernera mediana", 8, "Recupera toda la salud hasta tu máximo actual. Una vez por mazmorra.", "Frasco de cerveza"],
	["Cervecero enano", 9, "Mata instantáneamente al monstruo del combate actual, con las recompensas de una victoria normal. Una vez por mazmorra. No funciona contra el dragón.", "Furia"],
	["Ingeniera enana", 9, "Repite los 2d6 de sala una vez por sala, sin límite por mazmorra. Solo se activa antes de colocar la sala. Descarta el primer resultado y debes usar el segundo.", "Segunda tirada"],
	["Arquero elfo", 8, "Habilidad pasiva: +2 de daño con Arcos.", "Puntería"],
	["Guerrera humana", 10, "Duplica la suma de tus dados del siguiente asalto, no los bonos. Una vez por mazmorra, al inicio o entre asaltos.", "Grito de guerra"],
	["Hechicera elfa", 7, "Tres descargas por mazmorra. Alcance 1–3 en línea recta, sin paredes. Cada descarga: 1d6 de daño.  Sigue la reglas de un combate a distancia.", "Descarga"],
	["Matón ogro", 11, "Habilidad pasiva: +1 a la armadura, acumulable con el equipo. No puede usar objetos marcados como hechizos.", "Piel de piedra"],
	["Mago humano", 7, "Al empezar cada mazmorra, elige uno entre tres hechizos aleatorios que no tengas ya.", "Hechizo inicial"],
	["Exploradora hada", 6, "Escapa automáticamente de cualquier monstruo, sin represalias. No le afectan cepos, lanzas, cuchillas, fuego ni hoyos.", "Huida feérica"],
	["Guardia minotauro", 12, "1d6 de daño sin bonos ni críticos a un monstruo adyacente seleccionado. Sin límite de uso. Sigue la reglas de un combate a distancia.", "Embestida"]
]


static func mage_spell_candidates() -> Array[int]:
	var candidates: Array[int] = []
	for index: int in ObjectCatalog.object_data:
		var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
		if definition.is_magic and not has_object(index):
			candidates.append(index)
	return candidates


static func total_armor() -> int:
	# Base/passive armor stays separate from equipment to avoid double counting.
	return int(character.get("base_armor", 0)) + int(character.get("armor", 0)) + int(character.get("temp_armor", 0))


static func spell_rejection_reason(object_index: int) -> String:
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(object_index)
	if int(character.get("archetype", -1)) == 7 and definition != null and definition.is_magic:
		return "El Ogro · Matón no puede lanzar hechizos. Puedes conservarlos, inspeccionarlos y descartarlos."
	return ""


static func ranged_damage_bonus(object_index: int) -> int:
	return 2 if int(character.get("archetype", -1)) == 4 and object_index in [ObjectCatalog.Objects.BOW, ObjectCatalog.Objects.ELVEN_BOW] else 0


static func get_archetype_data(archetype_index: int) -> Dictionary:
	var entry: Array = ARCHETYPES[archetype_index]
	return {
		"archetype_name": entry[0], 
		"max_health": entry[1], 
		"ability": entry[2],
		"ability_name": entry[3]
	}


static func create_character(player_name: String, archetype_index: int, difficulty_index: int = 1):
	character.clear()
	var archetype_data: Dictionary = get_archetype_data(archetype_index)
	character = {
		"name": player_name.strip_edges(), 
		"archetype_name": archetype_data.archetype_name, 
		"archetype": archetype_index, 
		"ability": archetype_data.ability,
		"ability_name": archetype_data.ability_name,
		"health": archetype_data.max_health,
		"max_health": archetype_data.max_health,
		"lives": 1, 
		"difficulty": difficulty_index,
		
		"base_bonus": STRENGTH_BONUSES[difficulty_index] + (1 if archetype_index == 0 else 0),
		"bonus": 0,
		"temp_bonus": 0,
		"base_armor": 1 if archetype_index == 7 else 0, 
		"armor": 0,
		"temp_armor": 0,
		
		"inventory": [], 
		"equipment": {}, 
		"has_ring": false,
		"ring_health_bonus": 0,
		"has_bear": false,
		"beer_flask_used": false,
		"brewer_fury_used": false,
		"war_cry_used": false,
		"sorceress_bolts_left": 3,
		"mage_spell_chosen": false,
		"mage_spell_options": []
	}


#region inventory


static func has_object(index: int) -> bool:
	if index == ObjectCatalog.Objects.RING:
		return bool(character.get("has_ring", false))
	return bool(character.get("has_bear", false)) if index == ObjectCatalog.Objects.LOYAL_BEAR else index in character.get("inventory", [])


static func release_bear(message: String = "El Oso leal se marcha.") -> bool:
	if not has_object(ObjectCatalog.Objects.LOYAL_BEAR):
		return false
	character["has_bear"] = false
	Log.info(Log.paint(message, Log.GOLD))
	events.inventory_changed.emit()
	return true


static func add_object(index: int) -> bool:
	# The unique dungeon ring is collected on arrival, never through inventory.
	if index == ObjectCatalog.Objects.RING:
		return false
	if index == ObjectCatalog.Objects.LOYAL_BEAR:
		if has_object(index):
			return false
		character["has_bear"] = true
		events.inventory_changed.emit()
		return true
	var inventory: Array = character.inventory
	if inventory.size() >= INVENTORY_CAPACITY or index in inventory:
		printerr("cannot add object %s" % index)
		return false
	inventory.append(index)
	events.inventory_changed.emit()

	return true


static func remove_object(index: int) -> bool:
	if index == ObjectCatalog.Objects.RING:
		return false
	if index == ObjectCatalog.Objects.LOYAL_BEAR:
		return release_bear()
	var inventory: Array = character.inventory
	if index not in inventory:
		printerr("cannot remove object %s" % index)
		return false
	
	# Consuming an item must clear its slots even while its action is resolving.
	_unequip_object_internal(index)
	inventory.erase(index)
	events.inventory_changed.emit()
	return true


static func can_change_equipment() -> bool:
	return not equipment_change_guard.is_valid() or bool(equipment_change_guard.call())


static func try_auto_equip(index: int) -> bool:
	if index not in character.inventory or not spell_rejection_reason(index).is_empty():
		return false
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	# Ranged equipment is reserved for a validated shot, not ordinary pickup.
	if definition == null or definition.use_range > 0:
		return false
	var equipment: Dictionary = character.equipment
	if index in equipment.values():
		return false
	var slot_free: bool = false
	match definition.equipation_type:
		ObjectCatalog.EquipationType.ONE_HANDED:
			slot_free = not equipment.has("hand_1") or not equipment.has("hand_2")
		ObjectCatalog.EquipationType.TWO_HANDED:
			slot_free = not equipment.has("hand_1") and not equipment.has("hand_2")
		ObjectCatalog.EquipationType.ARMOR:
			slot_free = not equipment.has("armor")
		ObjectCatalog.EquipationType.SHOES:
			slot_free = not equipment.has("shoes")
	return slot_free and equip_object(index)


static func equip_object(index: int, validated_ranged_shot: bool = false) -> bool:
	var spell_reason: String = spell_rejection_reason(index)
	if not spell_reason.is_empty():
		Log.reject(Log.paint(spell_reason, Log.GOLD))
		return false
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	
	# Ordinary inventory toggles cannot bypass ranged target validation.
	if index in [ObjectCatalog.Objects.LOYAL_BEAR, ObjectCatalog.Objects.RING] or definition == null or (definition.use_range > 0 and not validated_ranged_shot):
		return false
		
	if not can_change_equipment() and not (validated_ranged_shot and definition.use_range > 0):
		return false
		
	var inventory: Array = character.inventory
	var equipment: Dictionary = character.equipment
	var equipment_before: Dictionary = equipment.duplicate()
	if index not in inventory:
		if not add_object(index):
			return false
			
		events.inventory_changed.emit()
	
	var object := ObjectCatalog.get_object_by_index(index)
	var object_type := object.equipation_type
	match object_type:
		ObjectCatalog.EquipationType.ONE_HANDED:
			if "hand_1" not in equipment:
				equipment.hand_1 = index
			elif "hand_2" not in equipment:
				equipment.hand_2 = index
			elif ObjectCatalog.get_object_by_index(equipment.hand_2).equipation_type == \
					ObjectCatalog.EquipationType.TWO_HANDED:
				equipment.hand_1 = index
				equipment.erase("hand_2")
			else:
				equipment.hand_2 = index
		ObjectCatalog.EquipationType.TWO_HANDED: 
			equipment.hand_1 = index
			equipment.hand_2 = index
		ObjectCatalog.EquipationType.ARMOR: 
			equipment.armor = index
		ObjectCatalog.EquipationType.SHOES: 
			equipment.shoes = index
			
	if equipment != equipment_before:
		Log.info("Equipas %s." % Log.paint(object.name, Log.GOLD))
		
	refresh_stats()
	events.equipment_changed.emit()
	if int(equipment_before.get("armor", -1)) == ObjectCatalog.Objects.RUSTY_ARMOR and int(equipment.get("armor", -1)) != ObjectCatalog.Objects.RUSTY_ARMOR and combat_active_query.is_valid() and bool(combat_active_query.call()):
		destroy_rusty_armor()
	return true


static func unequip_object(index: int) -> bool:
	if not can_change_equipment():
		return false
	if index == ObjectCatalog.Objects.RUSTY_ARMOR and int(character.equipment.get("armor", -1)) == index and combat_active_query.is_valid() and bool(combat_active_query.call()):
		return destroy_rusty_armor()
	return _unequip_object_internal(index)


static func destroy_rusty_armor() -> bool:
	# Internal consumption bypasses the manual guard and cannot recurse into it.
	if ObjectCatalog.Objects.RUSTY_ARMOR not in character.inventory:
		return false
	remove_object(ObjectCatalog.Objects.RUSTY_ARMOR)
	Log.info(Log.paint("La armadura oxidada se destruye.", Log.GOLD))
	return true


static func _unequip_object_internal(index: int) -> bool:
	var equipment: Dictionary = character.equipment
	var equipment_before: Dictionary = equipment.duplicate()
	# Remove every occupied slot first (two-handed objects occupy both hands).
	for equipment_key: String in equipment.keys():
		if equipment[equipment_key] == index:
			equipment.erase(equipment_key)
	if "hand_1" not in equipment and "hand_2" in equipment:
		equipment.hand_1 = equipment.hand_2
		equipment.erase("hand_2")
	if equipment != equipment_before:
		Log.info("Desequipas %s." % Log.paint(ObjectCatalog.get_object_by_index(index).name, Log.GOLD))
	refresh_stats()
	events.equipment_changed.emit()
	return true
	
	
# Internal action resolution: restore both hands atomically without relaxing the
# manual equipment guard or changing armor/shoes. Never resurrect spent items.
static func _restore_hand_equipment(hands: Dictionary) -> void:
	var equipment: Dictionary = character.equipment
	var before: Dictionary = equipment.duplicate()
	equipment.erase("hand_1")
	equipment.erase("hand_2")
	for slot: String in ["hand_1", "hand_2"]:
		if hands.has(slot) and int(hands[slot]) in character.inventory:
			equipment[slot] = int(hands[slot])
	if before == equipment:
		return
	Log.info(Log.paint("Restauras el equipo anterior de las manos.", Log.GOLD))
	refresh_stats()
	events.equipment_changed.emit()


static func refresh_stats():
	character.bonus = 0
	character.armor = 0
	for equipped_object in get_equipped_objects():
		character.bonus += equipped_object.bonus
		character.armor += equipped_object.armor
		
	Game.events.stats_changed.emit()


static func get_equipped_objects():
	var objects := []
	var object_names := []
	var equipment: Dictionary = character.equipment
	for equipment_key in equipment:
		var index: int = equipment[equipment_key]
		var object := ObjectCatalog.get_object_by_index(index)
		if object.name not in object_names:
			object_names.append(object.name)
			objects.append(object)
	return objects
	
#region
