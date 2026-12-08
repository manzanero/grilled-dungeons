class_name FairyEscapePreview
extends DungeonUi

var _last_active: bool = false


func _enter_tree() -> void:
	Game.create_character("Hada: huida gratuita", 9, 1)
	Game.dungeon_id = 1
	Game.character.health = 1
	Game.character.has_ring = true


func _ready() -> void:
	super._ready()
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT]:
		var cell: Cell = world.level.cells[world.player.grid_position + offset]
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	var ordinary: Cell = world.level.cells[world.player.grid_position + Vector2i.UP]
	ordinary.monster = MonsterCatalog.get_by_index(1)
	ordinary.room_content = RoomCatalog.RoomContent.MONSTER
	var dragon: Cell = world.level.cells[world.player.grid_position + Vector2i.RIGHT]
	dragon.monster = MonsterCatalog.get_by_index(0)
	dragon.is_exit = true
	dragon.room_content = RoomCatalog.RoomContent.MONSTER
	Game.add_object(ObjectCatalog.Objects.LOYAL_BEAR)
	# World initialization clears the attempt's ring; grant it after setup for the exit.
	Game.character.has_ring = true
	Game.events.inventory_changed.emit()
	world.player.combat.changed.connect(_trace_state)
	world.player.combat.finished.connect(_trace_finish)
	world.player.movement_state_changed.connect(_trace_return)
	room_hud._refresh()
	print("LIVE_FAIRY_ESCAPE_BOOT health=", Game.character.health, " bear=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR), " position=", world.player.grid_position)


func _trace_state() -> void:
	if world.player.combat.active == _last_active:
		return
	_last_active = world.player.combat.active
	print("LIVE_FAIRY_ENCOUNTER active=", _last_active, " dragon=", world.player.is_fighting_dragon(), " health=", Game.character.health, " bear=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR))


func _trace_finish(outcome: String) -> void:
	print("LIVE_FAIRY_ESCAPED outcome=", outcome, " dragon=", world.player.is_fighting_dragon(), " health=", Game.character.health, " bear=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR), " enemy_health=", world.player.combat.enemy_health, " enemy_max=", world.player.combat.enemy.max_health, " confirmation=", escape_confirmation.visible, " paused=", get_tree().paused)


func _trace_return() -> void:
	if not world.player.is_moving and not world.player.combat.active:
		print("LIVE_FAIRY_RETURN at_room_center=", world.player.global_position == world.player.current_cell.global_position, " health=", Game.character.health, " bear=", Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR))
