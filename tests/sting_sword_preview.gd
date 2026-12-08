class_name StingSwordPreview
extends DungeonUi


func _enter_tree() -> void:
	Game.create_character("Prueba de aguijón", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 40
	Game.character.max_health = 99
	# Ensure a successful hit for any real physical dice outcome.
	Game.character.base_bonus = 20


func _ready() -> void:
	super._ready()
	for step: int in range(2):
		var cell: Cell = world.level.cells[world.player.grid_position + Vector2i.UP * step]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var target: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	target.monster = MonsterCatalog.MonsterDefinition.new("Guardián de prueba", 60, 2, 2, MonsterCatalog.get_by_index(1).texture_path)
	target.room_content = RoomCatalog.RoomContent.MONSTER
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.STING_SWORD)
	player_hud._inventory_cards[0].activation_button.name = "EquipStingSwordButton"
	player_dice_tray.roll_timeout = 1.5
	player_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.roll_timeout = 1.5
	enemy_dice_tray.hold_seconds = 0.15
	enemy_dice_tray.result_ready.connect(_trace)
	room_hud._refresh()


func _trace(values: Array[int]) -> void:
	var result: Dictionary = world.player.combat.last_round
	if result.is_empty():
		return
	print("LIVE_STING blue=", result.player_dice, " red=", values, " player_total=", result.player_total, " enemy_total=", result.monster_total, " poison=", result.poison_damage, " damage=", result.damage_to_monster, " enemy_health=", world.player.combat.enemy_health, " round=", world.player.combat.round_number)
