class_name HealthPotionPreview
extends DungeonUi

var _health_before: int = -1
var _enemy_health_before: int = -1
var _position_before: Vector3


func _enter_tree() -> void:
	Game.create_character("Prueba de poción", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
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
	target.monster = MonsterCatalog.get_by_index(1)
	target.room_content = RoomCatalog.RoomContent.MONSTER
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.HEALTH_POTION)
	player_hud._inventory_cards[0].activation_button.name = "DrinkPotionButton"
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	world.player.combat.changed.connect(_capture)
	player_dice_tray.result_ready.connect(_trace)
	room_hud._refresh()


func _capture() -> void:
	if _health_before < 0 and world.player.combat.round_number == 1 and not world.player.combat.healing_roll_pending:
		_health_before = world.player.combat.health
		_enemy_health_before = world.player.combat.enemy_health
		_position_before = world.player.global_position
		print("LIVE_POTION_BEFORE health=", _health_before, " enemy=", _enemy_health_before, " round=", world.player.combat.round_number)


func _trace(values: Array[int]) -> void:
	if _health_before >= 0 and ObjectCatalog.Objects.HEALTH_POTION not in Game.character.inventory:
		print("LIVE_POTION_HEALED dice=", values, " before=", _health_before, " after=", world.player.combat.health, " bonuses=", player_dice_tray._result_bonuses, " consumed=true combat=", world.player.combat.active, " round=", world.player.combat.round_number, " enemy_unchanged=", _enemy_health_before == world.player.combat.enemy_health, " position_unchanged=", _position_before == world.player.global_position)
