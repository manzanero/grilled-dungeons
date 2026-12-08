class_name DungeonCheckpoint
extends RefCounted
## Checkpoints always describe entry, never the live map or pending actions.

const AUTO = 0
const SLOT_COUNT = 4
const VERSION = 1
const DUNGEON_PATH = "res://ui/dungeon_ui/dungeon_ui.tscn"
const MAX_BYTES = 65536
const CHARACTER_REQUIRED_INTS = ["archetype", "health", "max_health", "difficulty", "base_bonus", "base_armor", "bonus", "armor", "temp_bonus", "temp_armor"]
const CHARACTER_OPTIONAL_INTS = ["lives", "ring_health_bonus", "sorceress_bolts_left", "shield"]

# A prefix allows isolated tests without touching the player's saves.
static var default_file_prefix: String = "user://dungeon_checkpoint"
var file_prefix: String = default_file_prefix


static func capture(level_id: int, variant: int) -> Dictionary:
	return {
		"version": VERSION,
		"level": level_id,
		"variant": variant,
		"character": Game.character.duplicate(true),
	}


static func can_persist() -> bool:
	return not OS.has_feature("web") or OS.is_userfs_persistent()


static func enter(tree: SceneTree, checkpoint: Dictionary) -> Error:
	if not _valid(checkpoint):
		return ERR_INVALID_DATA
	var previous: Dictionary = Game.character
	var previous_level: int = Game.dungeon_id
	var previous_variant: int = Game.dungeon_variant
	var previous_difficulty: int = Game.difficulty
	Game.character = checkpoint.character.duplicate(true)
	Game.dungeon_id = checkpoint.level
	Game.dungeon_variant = checkpoint.variant
	Game.difficulty = Game.character.difficulty
	var error: Error = tree.change_scene_to_file(DUNGEON_PATH)
	if error != OK:
		Game.character = previous
		Game.dungeon_id = previous_level
		Game.dungeon_variant = previous_variant
		Game.difficulty = previous_difficulty
	return error


func read_slot(slot: int) -> Dictionary:
	var record: Dictionary = _latest(slot)
	return record.get("checkpoint", {})


func write_slot(slot: int, checkpoint: Dictionary) -> Error:
	if slot < AUTO or slot > SLOT_COUNT or not _valid(checkpoint):
		return ERR_INVALID_PARAMETER
	if not can_persist():
		return ERR_UNAVAILABLE
	# Alternate between two files. An interrupted write leaves the previous
	# record readable, and closing a final file triggers Godot's Web FS sync.
	var latest: Dictionary = _latest(slot)
	var generation: int = int(latest.get("generation", 0)) + 1
	var path: String = _path(slot, generation % 2)
	var data: String = JSON.stringify({"generation": generation, "checkpoint": checkpoint}, "  ", false, true) + "\n"
	if data.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_INVALID_DATA
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written: bool = file.store_string(data)
	file.close()
	if not written or _read_record(path).get("generation", 0) != generation:
		return ERR_FILE_CANT_WRITE
	return OK


func _path(slot: int, bank: int) -> String:
	return "%s_%d_%d.json" % [file_prefix, slot, bank]


func _latest(slot: int) -> Dictionary:
	if slot < AUTO or slot > SLOT_COUNT:
		return {}
	var first: Dictionary = _read_record(_path(slot, 0))
	var second: Dictionary = _read_record(_path(slot, 1))
	return first if first.get("generation", 0) > second.get("generation", 0) else second


func _read_record(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 4 or file.get_length() > MAX_BYTES:
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {}
	var payload: Dictionary = parser.data
	var checkpoint: Variant = payload.get("checkpoint")
	var generation: Variant = _json_integer(payload.get("generation"))
	if not generation is int or generation <= 0 or not checkpoint is Dictionary:
		return {}
	_restore_integer_fields(checkpoint)
	if not _valid(checkpoint):
		return {}
	return {"generation": generation, "checkpoint": checkpoint}


static func _json_integer(value: Variant) -> Variant:
	# JSON has one number type. Do not silently truncate fractional values.
	if value is float and is_finite(value) and absf(value) <= 9007199254740991.0 and floorf(value) == value:
		return int(value)
	return value


static func _restore_integer_fields(checkpoint: Dictionary) -> void:
	for key: String in ["version", "level", "variant"]:
		if checkpoint.has(key):
			checkpoint[key] = _json_integer(checkpoint[key])
	var character: Variant = checkpoint.get("character")
	if not character is Dictionary:
		return
	for key: String in CHARACTER_REQUIRED_INTS + CHARACTER_OPTIONAL_INTS:
		if character.has(key):
			character[key] = _json_integer(character[key])
	for key: String in ["inventory", "mage_spell_options"]:
		var items: Variant = character.get(key)
		if items is Array:
			for index: int in range(items.size()):
				items[index] = _json_integer(items[index])
	var equipment: Variant = character.get("equipment")
	if equipment is Dictionary:
		for slot: String in equipment:
			equipment[slot] = _json_integer(equipment[slot])


static func _valid(checkpoint: Dictionary) -> bool:
	var level: Variant = checkpoint.get("level")
	var variant: Variant = checkpoint.get("variant")
	var character: Variant = checkpoint.get("character")
	if checkpoint.get("version") != VERSION or not level is int or not variant is int or not character is Dictionary:
		return false
	if variant not in DungeonDefinition.variants_for_level(level):
		return false
	for key: String in CHARACTER_REQUIRED_INTS:
		if not character.get(key) is int:
			return false
	if character.archetype < 0 or character.archetype >= Game.ARCHETYPES.size() or character.difficulty < 0 or character.difficulty >= Game.DIFFICULTY_NAMES.size():
		return false
	if character.health < 1 or character.health > character.max_health or not character.get("name") is String or not character.get("has_bear") is bool or not character.get("has_ring") is bool:
		return false
	for key: String in ["archetype_name", "ability_name", "ability"]:
		if not character.get(key) is String:
			return false
	var inventory: Variant = character.get("inventory")
	var equipment: Variant = character.get("equipment")
	if not inventory is Array or inventory.size() > Game.INVENTORY_CAPACITY or not equipment is Dictionary:
		return false
	var seen: Dictionary[int, bool] = {}
	for item: Variant in inventory:
		if not item is int or seen.has(item) or ObjectCatalog.get_object_by_index(item) == null:
			return false
		seen[item] = true
	for slot: Variant in equipment:
		if not (slot is String or slot is StringName) or not equipment[slot] is int or not seen.has(equipment[slot]):
			return false
	return true
