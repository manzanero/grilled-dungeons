class_name LuckPendantPreview
extends DungeonUi

var _last_pending: bool = false


func _enter_tree() -> void:
	Game.create_character("Prueba del colgante", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99
	Game.character.base_bonus = 0


func _ready() -> void:
	super._ready()
	for step: int in range(2):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	# High bonus guarantees a damaging outcome without forcing any dice faces.
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 99, 2, 20, MonsterCatalog.get_by_index(1).texture_path)
	target.room_content = RoomCatalog.RoomContent.MONSTER
	Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT)
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	player_dice_tray.result_ready.connect(_trace.bind(false))
	enemy_dice_tray.result_ready.connect(_trace.bind(true))
	room_hud._refresh()


func _process(_delta: float) -> void:
	if luck_pendant != null and luck_pendant.pending != _last_pending:
		_last_pending = luck_pendant.pending
		print("LUCK_STATUS pending=", _last_pending, " health=", world.player.combat.health, " round=", world.player.combat.round_number, " used=", world.player.combat.luck_used, " final=", world.player.combat.last_round)


func _trace(values: Array[int], red: bool) -> void:
	print("LUCK_PHYSICAL ", "RED" if red else "BLUE", " values=", values, " health=", world.player.combat.health, " round=", world.player.combat.round_number, " pending=", luck_pendant.pending, " blue_label=", player_dice_tray.values_label.get_parsed_text(), " blue_last=", player_dice_tray.last_values)
