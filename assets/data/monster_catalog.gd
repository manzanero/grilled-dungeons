class_name MonsterCatalog


class MonsterDefinition:
	var name
	var health
	var dice
	var bonus
	var treassure
	
	func _init(new_name, new_health, new_dice, new_bonus):
		name = new_name
		health = new_health
		dice = new_dice
		bonus = new_bonus
		treassure = 2 if health > 9 else 1 if health > 5 else 0


# name, health, dice, bonus
const types: Array[Array] = [
	["Dragón Rojo", 20, 4, 0], # 0
	["Golem", 12, 2, 2], # 1
	["Hombre lobo", 10, 2, 3], # 2
	["Goblin", 5, 1, 1], # 3
	["Monstruo de Barro", 9, 2, 2], # 4
	["Zombi", 6, 1, 2], # 5
	["Esqueleto", 12, 2, 1], # 6
	["Momia", 7, 1, 4], # 7
	["Monje", 8, 2, 4], # 8
	["Estatua", 9, 2, 2], # 9
	["Trol", 10, 2, 4], # 10
	["Minotauro", 11, 2, 5], # 11
	["Serpiente Gigante", 13, 2, 6], # 12
	["Acechador", 15, 2, 7], # 13
	["Rey Goblin", 9, 2, 5], # 14
	["Señor Zombi", 9, 2, 3], # 15
]

static func get_by_index(index: int) -> MonsterDefinition:
	var data = types[index]
	return MonsterDefinition.new(data[0], data[1], data[2], data[3])
