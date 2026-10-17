class_name DungeonDefinition
extends RefCounted


static func load_dungeon(id: int) -> Dictionary:
	var result: Dictionary = {"theme": 0, "starting_item": 0, "rooms": {}, "monsters": {}}
	
	var path: String = "res://resources/dungeons/%d.txt" % id
	var text: String = FileAccess.get_file_as_string(path).replace("\r", "")
	var grid_lines: PackedStringArray = []
	for line: String in text.split("\n", true):
		if not line.begins_with("#"):
			grid_lines.append(line)
			continue
			
		var parts: PackedStringArray = line.trim_prefix("#").strip_edges().split("=", true, 1)
		if parts.size() != 2:
			continue
			
		var key: String = parts[0].strip_edges()
		var value: String = parts[1].strip_edges()
		if key == "theme":
			result.theme = value.to_int()
			
		if key == "starting_item":
			result[key] = value.to_int()
			
		elif key.begins_with("room."):
			var roll: int = key.get_slice(".", 1).to_int()
			var fields: PackedStringArray = value.split("|", true)
			var entry: Dictionary = {
				"index": fields[0].to_int(), 
				"content": fields[1].to_int(), 
				"count": fields[2].to_int(),
			}
			result["rooms"][roll] = entry
			
		elif key.begins_with("monster."):
			var roll: int = key.get_slice(".", 1).to_int()
			var fields: PackedStringArray = value.split("|", true)
			var index: int = fields[0].to_int()
			var entry: Dictionary = {
				"index": index, 
				"count": fields[1].to_int(),
				"used": 0,
				"killed": 0,
				"data": MonsterCatalog.get_by_index(index).data
			}
			result["monsters"][roll] = entry
			
	result["grid"] = "\n".join(grid_lines)
	return result

static func weight(roll: int) -> int:
	return 6 - absi(7 - roll) if roll >= 2 and roll <= 12 else 0

static func available(room_definition: Dictionary) -> bool:
	var count := int(room_definition.get("count", 0))
	var used := int(room_definition.get("used", 0))
	return count == 0 or used < count

static func probability(table: Dictionary, roll: int) -> float:
	if not available(table.get(roll, {})):
		return 0.0
	var total: int = 0
	for value: int in range(2, 13):
		if available(table.get(value, {})):
			total += weight(value)
	return 100.0 * weight(roll) / total if total > 0 else 0.0

static func get_roll(roll_pool: Dictionary) -> int:
	var any_available: bool = false
	for value: int in range(2, 13):
		if available(roll_pool.get(value, {})):
			any_available = true
	if not any_available:
		return 0
		
	# Real 2d6 rejection sampling: reroll exhausted types.
	while true:
		var roll: int = randi_range(1, 6) + randi_range(1, 6)
		if available(roll_pool.get(roll, {})):
			return roll
	return 0
