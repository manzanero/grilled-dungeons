class_name MonsterCatalog


class MonsterDefinition:
	var name
	var health
	var dice
	var bonus
	var treassure
	var texture_path
	var data: Dictionary:
		get:
			return {
				"name": name,
				"health": health,
				"dice": dice,
				"bonus": bonus,
				"treassure": treassure,
				"texture_path": texture_path,
			}
	
	func _init(new_name, new_health, new_dice, new_bonus, new_texture_path):
		name = new_name
		health = new_health
		dice = new_dice
		bonus = new_bonus
		texture_path = new_texture_path
		treassure = 2 if health > 9 else 1 if health > 5 else 0



# name, health, dice, bonus
const types: Array[Array] = [
	["Dragón Rojo", 20, 4, 0, "res://resources/monsters/dragon_rojo.png"], # 0
	["Golem", 12, 2, 2, "res://resources/monsters/golem.png"], # 1
	["Hombre Lobo", 10, 2, 3, "res://resources/monsters/hombre_lobo.png"], # 2
	["Goblin", 5, 1, 1, "res://resources/monsters/goblin.png"], # 3
	["Monstruo de Barro", 9, 2, 2, "res://resources/monsters/monstruo_de_barro.png"], # 4
	["Zombi", 6, 1, 2, "res://resources/monsters/zombi.png"], # 5
	["Esqueleto", 12, 2, 1, "res://resources/monsters/esqueleto.png"], # 6
	["Momia", 7, 1, 4, "res://resources/monsters/momia.png"], # 7
	["Monje", 8, 2, 4, "res://resources/monsters/monje.png"], # 8
	["Estatua", 9, 2, 2, "res://resources/monsters/estatua.png"], # 9
	["Trol", 10, 2, 4, "res://resources/monsters/troll.png"], # 10
	["Minotauro", 11, 2, 5, "res://resources/monsters/minotauro.png"], # 11
	["Serpiente Gigante", 13, 2, 6, "res://resources/monsters/serpiente_gigante.png"], # 12
	["Acechador", 15, 2, 7, "res://resources/monsters/acechador.png"], # 13
	["Rey Goblin", 9, 2, 5, "res://resources/monsters/rey_goblin.png"], # 14
	["Señor Zombi", 9, 2, 3, "res://resources/monsters/senor_zombi.png"], # 15
]

static func get_by_index(index: int) -> MonsterDefinition:
	var data = types[index]
	return MonsterDefinition.new(data[0], data[1], data[2], data[3], data[4])
