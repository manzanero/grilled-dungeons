class_name ObjectCatalog


enum EquipationType {
	NONE,
	ONE_HANDED,
	TWO_HANDED,
	ARMOR,
	SHOES,
}


enum Objects {
	ROCK_TRAP,  # (1, 1)
	FIRE_BALL,  # (1, 2)
	LUCK_PENDAT,  # (1, 3)
	MAGIC_VINE ,  # (1, 4)
	MAGIC_SANDALS,  # (1, 5)
	VAMPIRE_FANGS,  # (1, 6)
	TALKING_BOOTS,  # (2, 1)
	FLYING_DAGGERS,  # (2, 2)
	STING_SWORD,  # (2, 3)
	RUSTY_ARMOR,  # (2, 4)
	WITCH_DICE,  # (2, 5)
	IRON_AXE,  # (2, 6)
	INVISIBILITY_CLOAK,  # (3, 1) 
	STRENGTH_POTION,  # (3, 2)
	BOW,  # (3, 3)
	DRAGON_SONG,  # (3, 4)
	MAGIC_MAP,  # (3, 5)
	MAGIC_SHIELD,  # (3, 6)
	WOODEN_SHIELD,  # (4, 1)
	TELEPORT_CRYSTAL,  # (4, 2)
	STEEL_ARMOR,  # (4, 3)
	HEALTH_POTION,  # (4, 4)
	DRAGON_SCENT_POTION,  # (4, 5)
	BOMB,  # (4, 6)
	SCIMITAR,  # (5, 1)
	MACE,  # (5, 2)
	STAFF,  # (5, 3)
	ELVEN_BOW,  # (5, 4)
	MAGIC_ARMOR,  # (5, 5)
	DRAGON_SPEAR,  # (5, 6)
	STEEL_SHIELD,  # (6, 1)
	FURY_POTION,  # (6, 2)
	MAGIC_SWORD,  # (6, 3)
	LOYAL_BEAR,  # (6, 4)
	GREAT_STEEL_AXE,  # (6, 5)
	ICE_STAFF,  # (6, 6)
	
	CEREMONIAL_DAGGER,
	LEATHER_DOUBLET,
	RING,
	# Internal ranged-ability descriptor, absent from loot tables and inventory UI.
	SORCERESS_BOLT = -1,
	MINOTAUR_CHARGE = -2,
}


static var object_matrix := {
	Vector2i(1, 1): Objects.ROCK_TRAP,
	Vector2i(1, 2): Objects.FIRE_BALL,
	Vector2i(1, 3): Objects.LUCK_PENDAT,
	Vector2i(1, 4): Objects.MAGIC_VINE,
	Vector2i(1, 5): Objects.MAGIC_SANDALS,
	Vector2i(1, 6): Objects.VAMPIRE_FANGS,
	Vector2i(2, 1): Objects.TALKING_BOOTS,
	Vector2i(2, 2): Objects.FLYING_DAGGERS,
	Vector2i(2, 3): Objects.STING_SWORD,
	Vector2i(2, 4): Objects.RUSTY_ARMOR,
	Vector2i(2, 5): Objects.WITCH_DICE,
	Vector2i(2, 6): Objects.IRON_AXE,
	Vector2i(3, 1): Objects.INVISIBILITY_CLOAK,
	Vector2i(3, 2): Objects.STRENGTH_POTION,
	Vector2i(3, 3): Objects.BOW,
	Vector2i(3, 4): Objects.DRAGON_SONG,
	Vector2i(3, 5): Objects.MAGIC_MAP,
	Vector2i(3, 6): Objects.MAGIC_SHIELD,
	Vector2i(4, 1): Objects.WOODEN_SHIELD,
	Vector2i(4, 2): Objects.TELEPORT_CRYSTAL,
	Vector2i(4, 3): Objects.STEEL_ARMOR,
	Vector2i(4, 4): Objects.HEALTH_POTION,
	Vector2i(4, 5): Objects.DRAGON_SCENT_POTION,
	Vector2i(4, 6): Objects.BOMB,
	Vector2i(5, 1): Objects.SCIMITAR,
	Vector2i(5, 2): Objects.MACE,
	Vector2i(5, 3): Objects.STAFF,
	Vector2i(5, 4): Objects.ELVEN_BOW,
	Vector2i(5, 5): Objects.MAGIC_ARMOR,
	Vector2i(5, 6): Objects.DRAGON_SPEAR,
	Vector2i(6, 1): Objects.STEEL_SHIELD,
	Vector2i(6, 2): Objects.FURY_POTION,
	Vector2i(6, 3): Objects.MAGIC_SWORD,
	Vector2i(6, 4): Objects.LOYAL_BEAR,
	Vector2i(6, 5): Objects.GREAT_STEEL_AXE,
	Vector2i(6, 6): Objects.ICE_STAFF,
	
	Vector2i(1, 7): Objects.CEREMONIAL_DAGGER,
	Vector2i(1, 8): Objects.LEATHER_DOUBLET,
	Vector2i(8, 8): Objects.RING,
}


const OBJECT_ATLAS: Texture2D = preload("res://resources/ui/objects_64.png")
const ICON_SIZE = 64
static var _texture_cache: Dictionary = {}


static var object_data: Dictionary = {
	# [name, equipation_type, description, consumable, range, dice, is_magic, armor, bonus]
	Objects.ROCK_TRAP: ["Trampa de rocas", EquipationType.NONE,
			"Derrumba la sala y la convierte en X. Si estás dentro, te empuja a la última sala visitada y recibes 1d6 de daño. A distancia no recibes daño.", true, 0, 1, false, 0, 0],
	Objects.FIRE_BALL: ["Bola de fuego", EquipationType.NONE,
			"3 dados de daño.", true, 2, 3, true, 0, 0],
	Objects.LUCK_PENDAT: ["Colgante de la suerte", EquipationType.NONE,
			"En el inventario: si una tirada te hace perder vida, puedes repetir tu dado menor y aceptar el nuevo resultado. Una vez por combate o entrada en trampa/foso.", false, 0, 1, false, 0, 0],
	Objects.MAGIC_VINE: ["Enredadera mágica", EquipationType.NONE,
			"Planta enredaderas en una casilla despejada a distancia. Permanecen y causan 1d6 de daño a cada jugador o monstruo que entre.", true, 3, 1, true, 0, 0],
	Objects.MAGIC_SANDALS: ["Sandalias mágicas", EquipationType.SHOES,
			"Equipadas: se consumen al morir y te devuelven al inicio con 1 punto de salud, conservando tu progreso. Si el inicio está bloqueado, vuelves a la última sala visitada válida.", true, 0, 0, false, 0, 0],
	Objects.VAMPIRE_FANGS: ["Colmillos de vampiro", EquipationType.NONE,
			"En el inventario: recuperas 1 punto de salud por cada monstruo derrotado, incluido el dragón, sin superar tu salud máxima. También con ataques a distancia y peligros durante su acercamiento. No se consumen.", false, 0, 0, false, 0, 0],
	Objects.TALKING_BOOTS: ["Botas parlantes", EquipationType.SHOES,
			"Equipadas: evitas cepos, lanzas, cuchillas y fuego sin tirar dados ni recibir daño. No protegen de foso, gas, niebla ácida, enredaderas ni derrumbes. No se consumen y las trampas permanecen en la sala.", false, 0, 0, false, 0, 0],
	Objects.FLYING_DAGGERS: ["Dagas voladoras", EquipationType.NONE,
			"2 dados de daño.", true, 4, 2, true, 0, 0],
	Objects.STING_SWORD: ["Espada aguijón", EquipationType.ONE_HANDED,
			"+1 al combate. Equipada: cada vez que infliges daño al monstruo en un asalto, añades 1 de daño por veneno.", false, 0, 0, false, 0, 1],
	Objects.RUSTY_ARMOR: ["Armadura oxidada", EquipationType.ARMOR,
			"+1 armadura equipada. Se destruye al desequiparla o sustituirla durante un combate, y al finalizarlo por victoria, huida, derrota o rescate con sandalias. Fuera del combate puedes desequiparla sin destruirla.", true, 0, 0, false, 1, 0],
	Objects.WITCH_DICE: ["Dados de bruja", EquipationType.NONE,
			"En el inventario: si perderías vida en combate, puedes repetir todos los dados del monstruo. Conservas tus dados y los bonos; aceptas el nuevo resultado aunque empeore. Se consumen al resolver la repetición.", true, 0, 0, true, 0, 0],
	Objects.IRON_AXE: ["Hacha de hierro", EquipationType.ONE_HANDED,
			"+2 al combate.", false, 0, 0, false, 0, 2],
	Objects.INVISIBILITY_CLOAK: ["Capa de invisibilidad", EquipationType.NONE,
			"Al inicio o entre asaltos: tira 1d6 sin bonos. 1–3: te descubren y comienza un asalto automáticamente. 4–6: el monstruo se marcha con su tesoro. No funciona contra el dragón. Uso ilimitado", false, 0, 0, false, 0, 0],
	Objects.STRENGTH_POTION: ["Poción de fuerza", EquipationType.NONE,
			"Solo al comienzo o entre asaltos de un combate, sin tiradas ni acciones pendientes. Añade 1d6 físico a tus tiradas durante el resto de ese combate.", true, 0, 0, false, 0, 0],
	Objects.BOW: ["Arco", EquipationType.TWO_HANDED,
			"1 dado de daño.", false, 3, 1, false, 0, 0],
	Objects.DRAGON_SONG: ["Canción del dragón", EquipationType.NONE,
			"En el inventario: antes de recibir daño en un asalto contra cualquier monstruo, puedes consumirla para bloquear todo ese daño sin cambiar los dados.", true, 0, 0, true, 0, 0],
	Objects.MAGIC_MAP: ["Mapa mágico", EquipationType.NONE,
			"Selecciona una casilla no revelada y usa el mapa para transformarla en un cruce.", true, 0, 0, true, 0, 0],
	Objects.MAGIC_SHIELD: ["Escudo mágico", EquipationType.ONE_HANDED,
			"Equipado en una mano: +2 armadura y recuperas 1 de salud por monstruo derrotado.", false, 0, 0, false, 2, 0],
	Objects.WOODEN_SHIELD: ["Escudo de madera", EquipationType.ONE_HANDED,
			"+1 armadura.", false, 0, 0, false, 1, 0],
	Objects.TELEPORT_CRYSTAL: ["Cristal de transporte", EquipationType.NONE,
			"Selecciona un destino despejado a 1–5 casillas (horizontal + vertical), ignorando paredes y casillas intermedias. Si no está revelado, se convierte en un cruce. Al llegar se aplican sus efectos normales.", true, 5, 0, true, 0, 0],
	Objects.STEEL_ARMOR: ["Armadura de acero", EquipationType.ARMOR,
			"+1 armadura.", false, 0, 0, false, 1, 0],
	Objects.HEALTH_POTION: ["Poción de salud", EquipationType.NONE,
			"Bébela estando parado, también entre asaltos: recupera 2d6 de salud sin superar el máximo.", true, 0, 0, false, 0, 0],
	Objects.DRAGON_SCENT_POTION: ["Poción de olor a dragón", EquipationType.NONE,
			"Bébela al comienzo o entre asaltos: anula el bono del monstruo durante el resto del combate.", true, 0, 0, false, 0, 0],
	Objects.BOMB: ["Bomba", EquipationType.NONE,
			"Contra un monstruo: 2d6 de daño. O úsala para destruir las trampas y transformar la casilla en un cruce.", true, 4, 2, false, 0, 0],
	Objects.SCIMITAR: ["Cimitarra", EquipationType.ONE_HANDED,
			"+1 al combate.", false, 0, 0, false, 0, 1],
	Objects.MACE: ["Maza", EquipationType.ONE_HANDED,
			"+2 al combate.", false, 0, 0, false, 0, 2],
	Objects.STAFF: ["Bastón", EquipationType.TWO_HANDED,
			"+2 al combate.", false, 0, 0, false, 0, 2],
	Objects.ELVEN_BOW: ["Arco élfico", EquipationType.TWO_HANDED,
			"1 dado de daño.", false, 8, 1, false, 0, 0],
	Objects.MAGIC_ARMOR: ["Armadura mágica", EquipationType.ARMOR,
			"+2 armadura.", false, 0, 0, false, 2, 0],
	Objects.DRAGON_SPEAR: ["Lanza dragón", EquipationType.ONE_HANDED,
			"3 dados de daño. Solo contra el Dragón.", true, 4, 3, false, 0, 0],
	Objects.STEEL_SHIELD: ["Escudo de acero", EquipationType.ONE_HANDED,
			"+2 armadura.", false, 0, 0, false, 2, 0],
	Objects.FURY_POTION: ["Poción de furia", EquipationType.NONE,
			"Bébela al comienzo o entre asaltos: +4 al bono durante el resto del combate.", true, 0, 0, false, 0, 4],
	Objects.MAGIC_SWORD: ["Espada mágica", EquipationType.ONE_HANDED,
			"Equipada en una mano: +2 al combate y recuperas 1 de salud por monstruo derrotado.", false, 0, 0, false, 0, 2],
	Objects.LOYAL_BEAR: ["Oso leal", EquipationType.NONE,
			"Compañero pasivo: +1 dado de combate. Se marcha al completar la mazmorra, huir o morir. Al huir evita la pérdida de salud.", false, 0, 1, false, 0, 1],
	Objects.GREAT_STEEL_AXE: ["Gran hacha de acero", EquipationType.TWO_HANDED,
			"+3 al combate.", false, 0, 0, false, 0, 3],
	Objects.ICE_STAFF: ["Bastón de hielo", EquipationType.ONE_HANDED,
			"2 dados de daño.", false, 2, 2, false, 0, 0],
	Objects.CEREMONIAL_DAGGER: ["Daga ceremonial", EquipationType.ONE_HANDED,
			"+1 al combate.", false, 0, 0, false, 0, 2],
	Objects.LEATHER_DOUBLET: ["Bastón de hielo", EquipationType.ARMOR,
			"+1 armadura.", false, 0, 0, false, 1, 0],
	Objects.RING: ["Anillo mágico", EquipationType.NONE,
			"Al recogerlo, tira 1d6 físico sin bonos. Suma el resultado a tu salud actual y máxima. Permite acceder a la salida y combatir al dragón.", false, 0, 0, false, 0, 0],
}


class ObjectDefinition:
	var object: Objects
	var name: String
	var equipation_type: EquipationType
	var description: String
	var consumable: bool
	var use_range: int
	var use_dice: int
	var is_magic: bool
	var armor: int
	var bonus: int
	
	func _init(new_object: Objects, new_name: String, new_equipation_type: EquipationType, 
			new_description: String, new_consumable: bool, new_use_range: int, new_use_dice: int,
			new_is_magic: bool, new_armor: int, new_bonus: int) -> void:
		object = new_object
		name = new_name
		equipation_type = new_equipation_type
		description = new_description
		consumable = new_consumable
		use_range = new_use_range
		use_dice = new_use_dice
		is_magic = new_is_magic
		armor = new_armor
		bonus = new_bonus


static func get_basic_object_indices() -> Array[int]:
	# Only the original 6x6 dice table, in row/column order. No bonus items
	# (ceremonial dagger, leather doublet, ring) or internal abilities.
	var indices: Array[int] = []
	for row: int in range(1, 7):
		for column: int in range(1, 7):
			var coordinate: Vector2i = Vector2i(row, column)
			if object_matrix.has(coordinate):
				var index: int = int(object_matrix[coordinate])
				if object_data.has(index):
					indices.append(index)
	return indices


static func get_object_by_index(index: int) -> ObjectDefinition:
	if not object_data.has(index):
		return null
		
	var data: Array = object_data[index]
	return ObjectDefinition.new(index as Objects, data[0], data[1], 
			data[2], data[3], data[4], data[5], data[6], data[7], data[8])


static func get_object_by_vector(vector: Vector2i) -> ObjectDefinition:
	return get_object_by_index(int(object_matrix.get(vector, -1)))


static func get_texture(index: int) -> Texture2D:
	if _texture_cache.has(index):
		return _texture_cache[index] as Texture2D
		
	for coordinate: Vector2i in object_matrix:
		if int(object_matrix[coordinate]) != index:
			continue
			
		var texture: AtlasTexture = AtlasTexture.new()
		texture.atlas = OBJECT_ATLAS
		texture.region = Rect2((coordinate.y - 1) * ICON_SIZE, (coordinate.x - 1) * ICON_SIZE, ICON_SIZE, ICON_SIZE)
		texture.filter_clip = true
		_texture_cache[index] = texture
		return texture
	
	return null
