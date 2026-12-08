class_name VinesEnvironmentPreview
extends DungeonUi

var _vine_cell: Cell
var _monster_cell: Cell
var _plant_click: Control
var _monster_click: Control
var _seen_vines: bool = false
var _direction: Vector2i = Vector2i.UP


func _enter_tree() -> void:
	Game.create_character("Prueba de enredaderas", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	Game.character.base_bonus = 0


func _ready() -> void:
	super._ready()
	_direction = Vector2i.UP if world.player.grid_position.y >= 3 else Vector2i.DOWN
	for step: int in range(4):
		var cell: Cell = world.level.cells[world.player.grid_position + _direction * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	_vine_cell = world.level.cells[world.player.grid_position + _direction * 2]
	_monster_cell = world.level.cells[world.player.grid_position + _direction * 3]
	_monster_cell.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 30, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	_monster_cell.monster.treassure = 2
	_monster_cell.monster_roll = 7
	_monster_cell.room_content = RoomCatalog.RoomContent.MONSTER
	world.level.cells[world.player.grid_position + _direction].room_content = RoomCatalog.RoomContent.ACID_FOG_HAZARD
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.BOW)
	Game.add_object(ObjectCatalog.Objects.MAGIC_VINE)
	player_hud._inventory_cards[0].activation_button.name = "ShootBowButton"
	player_hud._inventory_cards[1].activation_button.name = "CastVineButton"
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	player_dice_tray.result_ready.connect(_trace.bind(false))
	enemy_dice_tray.result_ready.connect(_trace.bind(true))
	_plant_click = _click_marker("PlantTargetClick")
	_monster_click = _click_marker("MonsterTargetClick")
	world.camera._focus = world.player.current_cell.global_position + world.camera.focus_offset
	world.camera._update_camera()
	room_hud._refresh()


func _click_marker(marker_name: String) -> Control:
	var marker: Control = Control.new()
	marker.name = marker_name
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.size = Vector2(8, 8)
	add_child(marker)
	return marker


func _process(_delta: float) -> void:
	if not is_instance_valid(_plant_click):
		return
	_plant_click.global_position = render_surface.get_global_transform_with_canvas() * world.camera.camera.unproject_position(_vine_cell.global_position) - Vector2(4, 4)
	_monster_click.global_position = render_surface.get_global_transform_with_canvas() * world.camera.camera.unproject_position(_monster_cell.global_position) - Vector2(4, 4)
	if not _seen_vines and _vine_cell.room_content == RoomCatalog.RoomContent.VINES:
		_seen_vines = true
		print("LIVE_VINES_PLANTED content=", _vine_cell.room_content, " sprite=", RoomCatalog.get_content_texture(_vine_cell.room_content).resource_path, " consumed=", ObjectCatalog.Objects.MAGIC_VINE not in Game.character.inventory)


func _trace(values: Array[int], red: bool) -> void:
	var cell: Cell = world.ranged_attack.traversal.current_cell
	print("LIVE_VINES ", "RED" if red else "BLUE", " dice=", values, " travel=", world.ranged_attack.traversal.busy, " cell=", cell.grid_position if is_instance_valid(cell) else Vector2i(-1, -1), " monster_health=", cell.monster_health if is_instance_valid(cell) else -1, " combat_health=", world.player.combat.enemy_health, " hero_health=", world.player.combat.health, " round=", world.player.combat.round_number)
