class_name ActionSoundsPreview
extends DungeonUi
## Manual setups only. Effects are exercised through the real game controls.

var scenario: int = 0


func _enter_tree() -> void:
	Game.create_character("Prueba de sonidos", 5, 1)
	Game.dungeon_id = 1
	Game.character.health = 99
	Game.character.max_health = 99


func _ready() -> void:
	super._ready()
	for cell: Cell in world.level.cells.values():
		cell.is_exit = false
		cell.has_ring = false
		cell.monster = null
		cell.initialize(4, 0, true)
	world.action_sounds.played.connect(_trace_sound)
	player_dice_tray.roll_started.connect(_trace_roll.bind("azul"))
	enemy_dice_tray.roll_started.connect(_trace_roll.bind("rojo"))
	Game.events.log_added.connect(_trace_error)
	var overlay: CanvasLayer = CanvasLayer.new()
	overlay.layer = 100
	add_child(overlay)
	var choices: VBoxContainer = VBoxContainer.new()
	choices.position = Vector2(230, 200)
	overlay.add_child(choices)
	var titles: Array[String] = ["1 Poza no disponible", "2 Cofre sin espacio", "3 Objetos y poción", "4 Mapa mágico", "5 Recoger anillo", "6 Cofre disponible", "7 Bola de fuego", "8 Protecciones", "9 Foso", "10 Derrumbe"]
	for index: int in titles.size():
		var button: Button = Button.new()
		button.text = titles[index]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_prepare.bind(index))
		choices.add_child(button)
	_prepare(0)
	print("LIVE_ACTION_AUDIO_READY: controles numerados solo preparan; usar las acciones reales del juego.")


func _prepare(index: int) -> void:
	var player: Player = world.player
	if not player.can_change_equipment():
		Log.reject("Termina la acción pendiente antes de cambiar de prueba.")
		return
	scenario = index
	world.selection.clear()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	var cell: Cell = player.current_cell
	cell.room_content = RoomCatalog.RoomContent.EMPTY
	cell.room_inventory.clear()
	cell.healing_pool_used = false
	cell.chest_object_index = -1
	cell.treasures_remaining = 0
	player.combat.health = 99
	match index:
		0:
			cell.room_content = RoomCatalog.RoomContent.HEALING_POOL
		1:
			cell.room_content = RoomCatalog.RoomContent.TREASSURE
			cell.room_inventory = [ObjectCatalog.Objects.STAFF, ObjectCatalog.Objects.BOMB, ObjectCatalog.Objects.RUSTY_ARMOR, ObjectCatalog.Objects.FURY_POTION]
		2:
			Game.add_object(ObjectCatalog.Objects.STING_SWORD)
			Game.add_object(ObjectCatalog.Objects.HEALTH_POTION)
			cell.room_inventory = [ObjectCatalog.Objects.BOMB]
			player.combat.health = 70
		3:
			Game.add_object(ObjectCatalog.Objects.MAGIC_MAP)
			var target: Cell = world.level.cells[player.grid_position + Vector2i.UP]
			target.is_revealed = false
			world.selection.select_cell(target.grid_position)
		8:
			var target: Cell = world.level.cells[player.grid_position + Vector2i.UP]
			target.room_content = RoomCatalog.RoomContent.PIT
		9:
			# Previously determined chest reward; use the normal cached-reward action.
			cell.room_content = RoomCatalog.RoomContent.TREASSURE
			cell.chest_object_index = ObjectCatalog.Objects.ROCK_TRAP
		6, 7:
			var target: Cell = world.level.cells[player.grid_position + Vector2i.UP]
			target.monster = MonsterCatalog.get_by_index(1)
			target.room_content = RoomCatalog.RoomContent.MONSTER
			if index == 6:
				Game.add_object(ObjectCatalog.Objects.FIRE_BALL)
				world.selection.select_cell(target.grid_position)
			else:
				Game.add_object(ObjectCatalog.Objects.WITCH_DICE)
				Game.add_object(ObjectCatalog.Objects.LUCK_PENDAT)
				Game.add_object(ObjectCatalog.Objects.DRAGON_SONG)
				Game.character.base_bonus = -100
				player._encounter_cell = target
				player.combat.begin(target.monster)
		5:
			cell.room_content = RoomCatalog.RoomContent.TREASSURE
		4:
			Game.character.has_ring = false
			Game.character["ring_health_bonus"] = 0
			var target: Cell = world.level.cells[player.grid_position + Vector2i.UP]
			target.has_ring = true
	Game.refresh_stats()
	Game.events.equipment_changed.emit()
	Game.events.inventory_changed.emit()
	player.room_inventory_changed.emit(cell)
	player.cell_changed.emit(cell)
	print("LIVE_ACTION_AUDIO_SETUP scenario=", scenario, " health=", player.combat.health, " pool_disabled=", room_hud.healing_pool_drink_button.disabled)
	if index == 7:
		player.combat.fight_round()


func _trace_roll(color: String) -> void:
	print("LIVE_ACTION_ROLL_START color=", color, " magic_playing=", world.action_sounds.sounds[&"magic"].playing, " potion_playing=", world.action_sounds.sounds[&"potion"].playing, " equip_playing=", player_hud.equipment_sound.playing)


func _trace_sound(kind: StringName) -> void:
	var sound: AudioStreamPlayer = world.action_sounds.sounds[kind]
	print("LIVE_ACTION_AUDIO kind=", kind, " stream=", sound.stream.resource_path, " playing=", sound.playing)
	if kind == &"fall":
		_trace_fall_pause.call_deferred()


func _trace_fall_pause() -> void:
	print("LIVE_FALL_AFTER_RETREAT paused=", get_tree().paused, " playing=", world.action_sounds.sounds[&"fall"].playing, " always=", world.action_sounds.sounds[&"fall"].process_mode == Node.PROCESS_MODE_ALWAYS)


func _trace_error(level: int, _message: String) -> void:
	if level == Log.Level.WARNING:
		var sound: AudioStreamPlayer = (get_node("Log") as Log).error_sound
		print("LIVE_ACTION_AUDIO_ERROR scenario=", scenario, " stream=", sound.stream.resource_path, " playing=", sound.playing, " pool_used=", world.player.current_cell.healing_pool_used)
