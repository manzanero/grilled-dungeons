class_name RangedAttackPreview
extends DungeonUi

@export var lethal_target: bool = false

var _test_target: Cell
var _test_landing: Cell
var _target_click: Control


func _enter_tree() -> void:
	Game.create_character("Prueba de alcance", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	Game.character.base_bonus = 0


func _ready() -> void:
	super._ready()
	var direction: Vector2i = Vector2i.UP if world.player.grid_position.y >= 3 else Vector2i.DOWN
	for step: int in range(4):
		var cell: Cell = world.level.cells[world.player.grid_position + direction * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	_test_target = world.level.cells[world.player.grid_position + direction * 3]
	_test_landing = world.level.cells[world.player.grid_position + direction]
	_test_target.monster = MonsterCatalog.get_by_index(1)
	if lethal_target:
		_test_target.monster = MonsterCatalog.MonsterDefinition.new("Golem de prueba", 1, 2, 0, MonsterCatalog.get_by_index(1).texture_path)
		_test_target.monster.treassure = 2
	_test_target.room_content = RoomCatalog.RoomContent.MONSTER
	_test_target.monster_roll = 7
	world.level.metadata.monsters[7].used = 1
	world.level.metadata.monsters[7].killed = 0
	Game.character.inventory.clear()
	Game.add_object(ObjectCatalog.Objects.BOW)
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	player_dice_tray.result_ready.connect(_trace.bind(false))
	enemy_dice_tray.result_ready.connect(_trace.bind(true))
	world.camera._focus = world.player.current_cell.global_position + world.camera.focus_offset
	world.camera._update_camera()
	await get_tree().process_frame
	await get_tree().process_frame
	# Semantic click target that follows viewport resizing, but does not capture input.
	_target_click = Control.new()
	_target_click.name = "RangedTargetClick"
	_target_click.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_click.size = Vector2(8.0, 8.0)
	add_child(_target_click)
	_process(0.0)
	print("LIVE_RANGED_TARGET_SCREEN=", _target_click.global_position + Vector2(4.0, 4.0))
	print("LIVE_RANGED_BOW_BUTTON=", player_hud._inventory_cards[0].activation_button.get_path())


func _process(_delta: float) -> void:
	if not is_instance_valid(_target_click):
		return
	var point: Vector2 = world.camera.camera.unproject_position(_test_target.global_position)
	_target_click.global_position = render_surface.get_global_transform_with_canvas() * point - Vector2(4.0, 4.0)


func _trace(values: Array[int], red: bool) -> void:
	print("LIVE_LOOT selected=", world.selection.selected_cell == _test_target, " items=", _test_target.room_inventory, " pending=", world.player.chest_roll_pending, " remaining=", _test_target.treasures_remaining, " hero_cell=", world.player.grid_position)
	print("LIVE_RANGED ", "RED" if red else "BLUE", " faces=", values, " enemy_health=", world.player.combat.enemy_health, " round=", world.player.combat.round_number, " walking=", world.player.is_moving, " original_occupant=", _test_target.monster != null, " adjacent_occupant=", _test_landing.monster != null, " equipment=", Game.character.equipment)
