class_name GameSession
extends RefCounted

static var character: Dictionary = {}
static var dungeon_id: int = 1
static var unlocked_dungeons: Array[int] = [1]

const ARCHETYPES = [
	["Gnomo · Cocinero", 7, "Sartén: +1 a la tirada de combate."],
	["Mediano · Tabernero", 8, "Frasco de cerveza: recupera toda la salud (una vez por mazmorra)."],
	["Enano · Cervecero", 9, "Furia: muerte instantánea; no funciona contra el dragón."],
	["Enano · Ingeniero", 9, "Repite la tirada de camino; debes usar el segundo resultado."],
	["Elfo · Arquero", 8, "+2 de daño con arcos."],
	["Humano · Guerrero", 10, "Grito de guerra: duplica la tirada de combate (una vez por mazmorra)."],
	["Elfo · Hechicero", 7, "3 descargas: alcance 1–3, un dado de daño (una vez por mazmorra)."],
	["Ogro · Matón", 11, "Piel de piedra: +1 armadura; no puede lanzar hechizos."],
	["Humano · Mago", 7, "Elige un hechizo de la tabla de objetos (una vez por mazmorra)."],
	["Hada · Explorador", 6, "Vuela por encima y escapa de cualquier monstruo."],
	["Minotauro · Guardia", 12, "Embestida: alcance 1–2, un dado de daño (una vez por mazmorra)."]
]

static func archetype_for_roll(roll: int) -> Dictionary:
	if roll < 2 or roll > 12:
		return {}
	var entry: Array = ARCHETYPES[roll - 2]
	return {"archetype": entry[0], "health": entry[1], "ability": entry[2]}

static func create_character(player_name: String, roll: int) -> Dictionary:
	var result: Dictionary = archetype_for_roll(roll)
	if result.is_empty():
		return {}
	result.merge({"name": player_name.strip_edges(), "roll": roll, "max_health": result.health,
		"lives": -1, "base_melee": -1, "equipment_melee": 0,
		"armor": 1 if roll == 9 else 0, "inventory": [], "has_ring": false})
	return result

static func add_item(item: String) -> bool:
	var items: Array = character.get("inventory", [])
	if item.is_empty() or items.size() >= 8:
		return false
	items.append(item)
	character["inventory"] = items
	return true
