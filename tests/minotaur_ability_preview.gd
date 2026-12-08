class_name MinotaurAbilityPreview
extends DungeonUi

var _charges: int = 0


func _enter_tree() -> void:
	Game.create_character("Minotauro de prueba", 10, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
	Game.character.max_health = 99
	Game.character.base_bonus = 20


func _ready() -> void:
	super._ready()
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.UP + Vector2i.RIGHT]:
		var cell: Cell = world.level.cells[world.player.grid_position + offset]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var first: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	first.monster = MonsterCatalog.MonsterDefinition.new("Guardián débil", 1, 1, 0, MonsterCatalog.get_by_index(1).texture_path)
	first.room_content = RoomCatalog.RoomContent.MONSTER
	var second: Cell = world.level.cells[world.player.grid_position + Vector2i.UP + Vector2i.RIGHT]
	second.monster = MonsterCatalog.MonsterDefinition.new("Guardián resistente", 60, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	second.room_content = RoomCatalog.RoomContent.MONSTER
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.add_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	Game.equip_object(ObjectCatalog.Objects.MAGIC_SHIELD)
	player_hud.character_button.name = "MinotaurChargeButton"
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	world.player.cell_changed.connect(_trace_arrival)
	player_dice_tray.result_ready.connect(_trace_charge)
	enemy_dice_tray.result_ready.connect(_trace_round)
	world.player.move_to_adjacent(Vector2i.UP)
	world.player._process(100.0)
	room_hud._refresh()
	print("LIVE_MINOTAUR_READY base_bonus=", Game.character.base_bonus, " equipment=", Game.character.equipment)


func _trace_arrival(cell: Cell) -> void:
	print("LIVE_MINOTAUR_ARRIVAL position=", cell.grid_position, " center=", world.player.global_position == cell.global_position, " active=", world.player.combat.active)


func _trace_charge(values: Array[int]) -> void:
	if values.size() != 1:
		return
	_charges += 1
	print("LIVE_MINOTAUR_CHARGE number=", _charges, " physical=", values, " formula=", player_dice_tray.values_label.get_parsed_text(), " enemy_health=", world.player.combat.enemy_health, " outcome=", world.player.combat.outcome, " round=", world.player.combat.round_number, " equipment=", Game.character.equipment)


func _trace_round(values: Array[int]) -> void:
	print("LIVE_MINOTAUR_NORMAL_ROUND monster_faces=", values, " player_faces=", world.player.combat.last_round.get("player_dice", []), " round=", world.player.combat.round_number, " equipment=", Game.character.equipment)
