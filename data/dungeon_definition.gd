class_name DungeonDefinition
extends RefCounted


const LEVEL_COUNT = 5
const MAP_DIRECTORY = "res://resources/dungeons"


static func variants_for_level(id: int) -> Array[int]:
	var variants: Array[int] = []
	if id < 1 or id > LEVEL_COUNT:
		return variants
	for file: String in DirAccess.get_files_at(MAP_DIRECTORY):
		if not file.ends_with(".txt"):
			continue
		var parts: PackedStringArray = file.get_basename().split("-")
		if parts.size() != 2 or parts[0] != str(id) or not parts[1].is_valid_int():
			continue
		var variant: int = parts[1].to_int()
		if variant > 0 and parts[1] == str(variant):
			variants.append(variant)
	variants.sort()
	return variants


static func load_dungeon(id: int, variant: int = 1) -> Dictionary:
	if id < 1 or id > LEVEL_COUNT or variant < 1:
		return {}
	var path: String = "%s/%d-%d.txt" % [MAP_DIRECTORY, id, variant]
	if not FileAccess.file_exists(path):
		return {}
	var result: Dictionary = {"theme": 0, "starting_item": 0, "rooms": {}, "monsters": {}}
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
				"used": 0,
				"consumed": 0,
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

static func resolve_roll(table: Dictionary, rolled_value: int) -> int:
	if rolled_value < 2 or rolled_value > 12:
		return 0
	# At most one complete lap; missing entries are not unlimited entries.
	for offset: int in range(11):
		var candidate: int = 2 + posmod(rolled_value - 2 + offset, 11)
		if table.has(candidate) and available(table[candidate]):
			return candidate
	return 0


static func probability(table: Dictionary, roll: int) -> float:
	if not table.has(roll) or not available(table[roll]):
		return 0.0
	var outcomes: int = 0
	for value: int in range(2, 13):
		if resolve_roll(table, value) == roll:
			outcomes += weight(value)
	return 100.0 * outcomes / 36.0

static func get_roll(roll_pool: Dictionary) -> int:
	# Legacy non-physical caller: one 2d6 roll, then the same circular rule.
	if resolve_roll(roll_pool, 2) == 0:
		return 0
	var roll: int = randi_range(1, 6) + randi_range(1, 6)
	return resolve_roll(roll_pool, roll)
