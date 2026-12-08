class_name RockfallRemotePreview
extends RangedLethalLootPreview

var _original_matrix: Dictionary = {}


func _enter_tree() -> void:
	super._enter_tree()
	# Fixture table only; neither the damage dice nor treasure faces are forced.
	_original_matrix = ObjectCatalog.object_matrix.duplicate()
	for index: int in ObjectCatalog.object_data:
		ObjectCatalog.get_texture(index)
	for coordinate: Vector2i in ObjectCatalog.object_matrix:
		ObjectCatalog.object_matrix[coordinate] = ObjectCatalog.Objects.ROCK_TRAP


func _trace(values: Array[int], red: bool) -> void:
	print("ROCKFALL_REMOTE dice=", values, " health=", world.player.combat.health, " hero=", world.player.grid_position, " moving=", world.player.is_moving, " collapsed=", _test_target.is_rockfall, " type=", _test_target.index, " damage_pending=", world.player.trap_roll_pending, " selected=", world.selection.selected_cell == _test_target)
	super._trace(values, red)


func _exit_tree() -> void:
	ObjectCatalog.object_matrix = _original_matrix
