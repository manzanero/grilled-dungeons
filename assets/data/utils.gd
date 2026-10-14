class_name Utils
extends Node


static func dir_to_int(direction: Vector2i) -> int:
	match direction:
		Vector2i.UP: return 0
		Vector2i.RIGHT: return 1
		Vector2i.DOWN: return 2
		Vector2i.LEFT: return 3
	return -1
