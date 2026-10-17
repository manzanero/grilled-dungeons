class_name RoomCatalog


enum RoomType {
	EMPTY,  # 0
	CORRIDOR,  # 1
	CORNER,  # 2
	FORK,  # 3
	INTERSECTION,  # 4
	BLOCK,  # 5
}


enum RoomContent {
	EMPTY,  # 0
	MONSTER,  # 1
	SPRING_TRAP,  # 2
	SPEAR_TRAP,  # 3
	BLADE_TRAP,  # 4
	FIRE_TRAP,  # 5
	GAS_HAZARD,  # 6
	ACID_FOG_HAZARD,  # 7
	PIT,  # 8
	TREASSURE,  # 9
	HEALING_POOL,  # 10
}


class RoomDefinition:
	var type: RoomType
	var theme_index: int
	var mesh_path: String
	var open_n := [false, false, false, false]
	var open_e := [false, false, false, false]
	var open_s := [false, false, false, false]
	var open_w := [false, false, false, false]
	
	func _init(new_type: RoomType, new_theme_index: int, opened: Array, new_mesh_path: String):
		type = new_type
		theme_index = new_theme_index
		mesh_path = new_mesh_path
		open_n = opened.duplicate()
		open_e = [open_n[-1]] + open_n.slice(0, -1)
		open_s = [open_e[-1]] + open_e.slice(0, -1)
		open_w = [open_s[-1]] + open_s.slice(0, -1)
	
	func get_openned_ways(quarter_rotation) -> Array:
		# get the ways the player can passthrought
		
		match quarter_rotation:
			0: return open_n
			1: return open_e
			2: return open_s
			3: return open_w
		return [false, false, false, false]

# type, theme, opened ways, mesh path
const types: Array[Array] = [
	[RoomType.EMPTY, 0, [true, true, true, true], "res://resources/rooms/meshes/cell_0/cell_0.obj"],
	[RoomType.CORRIDOR, 0, [true, false, true, false], "res://resources/rooms/meshes/cell_1/cell_1.obj"],
	[RoomType.CORNER, 0, [false, true, true, false], "res://resources/rooms/meshes/cell_2/cell_2.obj"],
	[RoomType.FORK, 0, [false, true, true, true], "res://resources/rooms/meshes/cell_3/cell_3.obj"],
	[RoomType.INTERSECTION, 0, [true, true, true, true], "res://resources/rooms/meshes/cell_4/cell_4.obj"],
	[RoomType.BLOCK, 0, [false, false, false, false], "res://resources/rooms/meshes/cell_x/cell_x.obj"],
]

static func get_by_index(index: int) -> RoomDefinition:
	var data = types[index]
	return RoomDefinition.new(data[0], data[1], data[2], data[3])
