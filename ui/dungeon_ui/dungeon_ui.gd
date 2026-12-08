class_name DungeonUi
extends Control

const DAMAGE_CHOICE_SCENE: PackedScene = preload("res://ui/dice/damage_protection_choice.tscn")
const MAGE_CHOICE_SCENE: PackedScene = preload("res://ui/dungeon_ui/mage_spell_choice.tscn")
const ESCAPE_SCENE: PackedScene = preload("res://ui/dungeon_ui/escape_confirmation.tscn")
const GUIDE_SCENE: PackedScene = preload("res://ui/dungeon_ui/dungeon_guide.tscn")
const INTRO_SCENE: PackedScene = preload("res://ui/dungeon_ui/dungeon_intro.tscn")
const COMPLETION_SCENE: PackedScene = preload("res://ui/dungeon_ui/dungeon_completed.tscn")
const MAIN_MENU_PATH: String = "res://ui/main_menu/main_menu.tscn"
const DUNGEON_PATH: String = "res://ui/dungeon_ui/dungeon_ui.tscn"
const PLAYER_HUD = preload("res://ui/dungeon_ui/player_hud.gd")
const ROOM_HUD = preload("res://ui/dungeon_ui/room_hud.gd")
const COMBAT_SEQUENCE = preload("res://ui/dice/combat_dice_sequence.gd")
const LOG_RICH_TEXT_LABEL = preload("uid://hjkqfe1ct0dq")

var _completion_pending: bool = false
var luck_pendant: LuckPendant
var damage_choice: DamageProtectionChoice
var escape_confirmation: EscapeConfirmation
var mage_spell_choice: MageSpellChoice
var level_intro: DungeonIntro
var dungeon_guide: DungeonGuide
var joystick_input: DungeonJoystickInput

@onready var world_area: Control = %WorldArea
@onready var help_panel: PanelContainer = %HelpPanelContainer
@onready var hide_help_button: Button = %HideHelpPanelButton
@onready var render_surface: Control = %RenderSurface
@onready var world: World = %World
@onready var monster_cards: Control = %MonsterCards
@onready var room_cards: Control = %RoomCards
@onready var level_actions: LevelActions = %LevelActions
@onready var combat_dice_sequence: CombatDiceSequence = %CombatDiceSequence
@onready var player_hud: PlayerHud = %PlayerHud
@onready var room_hud: RoomHud = %RoomHud
@onready var player_dice_tray: DiceTray = %PlayerDiceTray
@onready var enemy_dice_tray: DiceTray = %EnemyDiceTray
@onready var logs_container: VBoxContainer = %LogsContainer

# world resolution
var _resolution_update_queued: bool = false

func _on_log_added(_level: Log.Level, message: String) -> void:
	if not is_instance_valid(logs_container) or not logs_container.is_inside_tree():
		return
	var scroll: ScrollContainer = logs_container.get_parent() as ScrollContainer
	var follow: bool = scroll != null and scroll.get_v_scroll_bar().value + scroll.get_v_scroll_bar().page >= scroll.get_v_scroll_bar().max_value - 4.0
	var log_label: RichTextLabel = LOG_RICH_TEXT_LABEL.instantiate() as RichTextLabel
	logs_container.add_child(log_label)
	log_label.text = message
	if follow:
		scroll.ensure_control_visible.call_deferred(log_label)
		
		
func _ready() -> void:
	if not is_instance_valid(world.player):
		get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)
		return
	Game.events.log_added.connect(_on_log_added)
	
	Log.info("%s entra en la %s · %s." % [Log.paint(str(Game.character.name), Log.BLUE), Log.paint("mazmorra %d" % Game.dungeon_id, Log.GOLD), Log.paint(str(Game.character.archetype_name), Log.MUTED)])
	
	enemy_dice_tray.visible = false
	combat_dice_sequence.bind_encounter(world.player.combat, player_dice_tray, enemy_dice_tray)
	world.construction.bind_dice(player_dice_tray)
	world.player.bind_trap_dice(player_dice_tray)
	world.ranged_attack.bind_dice(player_dice_tray)
	world.ranged_attack.traversal.bind_dice(enemy_dice_tray)
	damage_choice = DAMAGE_CHOICE_SCENE.instantiate() as DamageProtectionChoice
	add_child(damage_choice)
	damage_choice.bind_player(world.player)
	combat_dice_sequence.choice = damage_choice
	luck_pendant = LuckPendant.new()
	luck_pendant.dialog = damage_choice
	luck_pendant.name = "LuckPendant"
	add_child(luck_pendant)
	luck_pendant.bind_tray(player_dice_tray)
	combat_dice_sequence.luck = luck_pendant
	combat_dice_sequence.witch = WitchDice.new()
	combat_dice_sequence.witch.name = "WitchDice"
	add_child(combat_dice_sequence.witch)
	combat_dice_sequence.witch.bind_tray(enemy_dice_tray)
	world.player.luck = luck_pendant
	world.player.health_potion = HealthPotion.new()
	world.player.health_potion.name = "HealthPotion"
	add_child(world.player.health_potion)
	world.player.health_potion.bind_player(world.player, player_dice_tray)
	world.player.invisibility_cloak = InvisibilityCloak.new()
	world.player.invisibility_cloak.name = "InvisibilityCloak"
	add_child(world.player.invisibility_cloak)
	world.player.invisibility_cloak.bind_player(world.player, player_dice_tray)
	world.player.magic_ring = MagicRing.new()
	world.player.magic_ring.name = "MagicRing"
	add_child(world.player.magic_ring)
	world.player.magic_ring.bind_player(world.player, player_dice_tray)
	world.player.sandals_activated.connect(_on_sandals_activated)
	player_hud.bind_player(world.player, world.ranged_attack, world.construction)
	room_hud.displayed_enemy_changed.connect(_on_displayed_enemy_changed)
	world.selection.dice_trays = [player_dice_tray, enemy_dice_tray]
	world.player.equipment_dice_trays = [player_dice_tray, enemy_dice_tray]
	room_hud.bind_player(world.player, world.construction, world.selection)
	level_actions.initialize(world, player_dice_tray, enemy_dice_tray)
	dungeon_guide = GUIDE_SCENE.instantiate() as DungeonGuide
	add_child(dungeon_guide)
	level_actions.bind_guide(dungeon_guide, {
		"world": world_area,
		"movement_joystick": %VirtualJoystickLeft,
		"rotation_joystick": %VirtualJoystickRight,
		"inventory": player_hud,
		"retreat": %LeaveButton,
		"combat": room_hud,
		"menu": %MenuButton,
	})
	(%LeaveButton as Button).pressed.connect(level_actions.request_leave)
	(%MenuButton as Button).pressed.connect(level_actions.open_pause_menu)
	escape_confirmation = ESCAPE_SCENE.instantiate() as EscapeConfirmation
	add_child(escape_confirmation)
	escape_confirmation.bind_player(world.player)
	
	# game representation
	_on_start_game(world.level.metadata)
	world.monsters_updated.connect(_on_update_monsters)
	world.construction.cell_built.connect(_on_room_built)
	world.player.dungeon_completed.connect(_on_dungeon_completed)
	world.player.chest_opened.connect(_on_chest_opened)
	world.player.healing_pool_drunk.connect(_on_healing_pool_drunk)
	
	hide_help_button.toggled.connect(_on_help_toggled)
	hide_help_button.set_pressed_no_signal(help_panel.visible)
	_on_help_toggled(help_panel.visible)
	# world resolution
	world_area.resized.connect(_queue_world_resolution_update)
	get_viewport().size_changed.connect(_queue_world_resolution_update)
	_queue_world_resolution_update()
	# World has already granted the dungeon's starting item before this choice.
	mage_spell_choice = MAGE_CHOICE_SCENE.instantiate() as MageSpellChoice
	mage_spell_choice.name = "MageSpellChoice"
	add_child(mage_spell_choice)
	mage_spell_choice.bind_player(world.player)
	_begin_level.call_deferred()
	joystick_input = DungeonJoystickInput.new()
	joystick_input.name = "JoystickInput"
	joystick_input.camera_stick_changed.connect(world.camera.apply_camera_stick)
	add_child(joystick_input)
	joystick_input.bind_controls(world.player, [
		%VirtualJoystickLeft as VirtualJoystick,
		%VirtualJoystickRight as VirtualJoystick,
	])
	dungeon_guide.visibility_changed.connect(_sync_guide_joysticks)
	_sync_guide_joysticks()
	
	
func _sync_guide_joysticks() -> void:
	var mode: VirtualJoystick.VisibilityMode = VirtualJoystick.VISIBILITY_ALWAYS if dungeon_guide.is_visible_in_tree() else VirtualJoystick.VISIBILITY_WHEN_TOUCHED
	for joystick: VirtualJoystick in [%VirtualJoystickLeft, %VirtualJoystickRight]:
		joystick.visibility_mode = mode


func _begin_level() -> void:
	if not is_inside_tree():
		return
	# Only the campaign entry scene owns the intro; embedded worlds and previews
	# can still initialize the HUD without interrupting their host.
	if scene_file_path != DUNGEON_PATH or get_tree().current_scene != self:
		mage_spell_choice.start()
		return
	level_actions.capture_checkpoint()
	level_intro = INTRO_SCENE.instantiate() as DungeonIntro
	add_child(level_intro)
	level_intro.continued.connect(_after_level_intro, CONNECT_ONE_SHOT)
	level_intro.show_level(world.level.dungeon_id, int(world.level.metadata.get("starting_item", -1)))


func _after_level_intro() -> void:
	var show_guide: bool = Game.show_first_game_guide
	Game.show_first_game_guide = false
	if show_guide and level_actions.open_guide():
		PlayerPreferences.mark_guide_seen()
		dungeon_guide.closed.connect(mage_spell_choice.start, CONNECT_ONE_SHOT)
	else:
		mage_spell_choice.start()


func _on_help_toggled(shown: bool) -> void:
	help_panel.visible = shown
	# Existing centered, visual-only offset keeps the button's hit area unchanged.
	hide_help_button.offset_transform_rotation = -PI if shown else 0.0
	_queue_world_resolution_update()


func _on_sandals_activated() -> void:
	world.player.magic_ring.cancel()
	world.player.invisibility_cloak.cancel()
	world.player.health_potion.cancel()
	world.ranged_attack.cancel()
	world.construction.cancel_pending_roll()
	combat_dice_sequence.cancel()
	world.selection.clear()
	enemy_dice_tray.cancel_roll()
	enemy_dice_tray.hide()


func _on_displayed_enemy_changed(enemy: MonsterCatalog.MonsterDefinition) -> void:
	if is_instance_valid(world.ranged_attack) and is_instance_valid(world.ranged_attack.traversal) and world.ranged_attack.traversal.busy:
		return
	combat_dice_sequence.cancel()
	enemy_dice_tray.cancel_roll()
	enemy_dice_tray.visible = enemy != null
	if enemy != null:
		enemy_dice_tray.prepare_dice(enemy.dice)


func _on_dungeon_completed() -> void:
	if _completion_pending:
		return
	_completion_pending = true
	world.player.is_completed = true
	var finished_level: int = world.level.dungeon_id
	var campaign_won: bool = finished_level == DungeonDefinition.LEVEL_COUNT
	Log.info(Log.paint("¡Campaña completada!" if campaign_won else "¡Mazmorra completada!", Log.GREEN))
	var message: CanvasLayer = COMPLETION_SCENE.instantiate() as CanvasLayer
	var subtitle: Label = message.get_node("%Subtitle") as Label
	if campaign_won:
		(message.get_node("%Title") as Label).text = "¡Campaña completada!"
		subtitle.text = "Has superado los cinco niveles. Volviendo al menú principal…"
	else:
		subtitle.text = "Preparando el nivel %d" % [finished_level + 1]
	add_child(message)
	await get_tree().create_timer(2.0, false).timeout
	var error: Error = _advance_campaign(finished_level)
	if error != OK:
		Log.reject(Log.paint("No se pudo continuar la campaña: %s." % error_string(error), Log.GOLD))
		message.queue_free()
		_completion_pending = false
		world.player.is_completed = false


func _advance_campaign(finished_level: int) -> Error:
	if finished_level == DungeonDefinition.LEVEL_COUNT:
		return get_tree().change_scene_to_file(MAIN_MENU_PATH)
	var previous_id: int = Game.dungeon_id
	var previous_variant: int = Game.dungeon_variant
	var previous_character: Dictionary = Game.character
	if not Game.select_dungeon(finished_level + 1):
		return ERR_FILE_NOT_FOUND
	Game.character = Game.character_for_next_dungeon()
	var error: Error = get_tree().change_scene_to_file(DUNGEON_PATH)
	if error != OK:
		Game.dungeon_id = previous_id
		Game.dungeon_variant = previous_variant
		Game.character = previous_character
	return error


#region game representation

func _on_start_game(game_data: Dictionary):
	_on_start_monsters(game_data.monsters)
	_on_start_rooms(game_data.rooms)


func _on_start_rooms(rooms_data: Dictionary) -> void:
	for roll: int in rooms_data:
		var room: Dictionary = rooms_data[roll]
		var definition: RoomCatalog.RoomDefinition = RoomCatalog.get_by_index(int(room.get("index", 0)))
		var room_card: RoomCard = room_cards.get_node("RoomCard%s" % roll) as RoomCard
		room_card.room_roll = roll
		room_card.room_texture_path = "res://resources/rooms/previews/" + definition.mesh_path.get_file().get_basename() + ".png"
		room_card.room_content = int(room.get("content", 0)) as RoomCatalog.RoomContent
	_on_update_rooms(rooms_data)


func _on_update_rooms(rooms_data: Dictionary) -> void:
	for roll: int in rooms_data:
		var room: Dictionary = rooms_data[roll]
		var room_card: RoomCard = room_cards.get_node("RoomCard%s" % roll) as RoomCard
		room_card.room_count = int(room.get("count", 0))
		room_card.room_used = int(room.get("used", 0))
		room_card.room_consumed = int(room.get("consumed", 0))


func _on_healing_pool_drunk(_cell: Cell) -> void:
	_on_update_rooms(world.level.metadata.rooms)


func _on_chest_opened(_cell: Cell, _object_index: int) -> void:
	_on_update_rooms(world.level.metadata.rooms)


func _on_room_built(_cell: Cell) -> void:
	Log.info("Sala fijada en %s · entrada %s." % [Log.paint(str(_cell.grid_position), Log.GOLD), Log.paint(str(_cell.room_roll), Log.BLUE)])
	_on_update_rooms(world.level.metadata.rooms)
	_on_update_monsters(world.level.metadata.monsters)


func _on_start_monsters(monters_data: Dictionary):
	_on_update_monsters(monters_data)
	
	for roll in monters_data:
		var monster: Dictionary = monters_data[roll]
		var monster_data: Dictionary = monster.data
		var monster_card: MonsterCard = monster_cards.get_node("MonsterCard%s" % roll)
		monster_card.monster_name = monster_data.get("name")
		monster_card.monster_health = monster_data.get("max_health")
		monster_card.monster_dice = monster_data.get("dice")
		monster_card.monster_bonus = monster_data.get("bonus")
		monster_card.monster_texture_path = monster_data.get("texture_path")


func _on_update_monsters(monters_data: Dictionary):
	for roll in monters_data:
		var monster: Dictionary = monters_data[roll]
		var monster_card: MonsterCard = monster_cards.get_node("MonsterCard%s" % roll)
		monster_card.monster_count = monster.get("count")
		monster_card.monster_used = monster.get("used")
		monster_card.monster_killed = monster.get("killed", 0)

#endregion


#region world resolution

func _queue_world_resolution_update() -> void:
	if _resolution_update_queued:
		return
		
	_resolution_update_queued = true
	_apply_world_resolution_update.call_deferred()

func _apply_world_resolution_update() -> void:
	_resolution_update_queued = false
	# Reloading or advancing detaches this scene before deferred work runs.
	if is_inside_tree():
		_update_world_resolution()

func _update_world_resolution() -> void:
	var screen_transform: Transform2D = get_viewport().get_screen_transform() * world_area.get_global_transform_with_canvas()
	var pixel_scale := Vector2(screen_transform.x.length(), screen_transform.y.length())
	if pixel_scale.x <= 0.0 or pixel_scale.y <= 0.0 or world_area.size.x <= 0.0 or world_area.size.y <= 0.0:
		return
		
	var pixel_size: Vector2 = Vector2(maxf(2.0, roundf(world_area.size.x * pixel_scale.x)), maxf(2.0, roundf(world_area.size.y * pixel_scale.y)))
	var surface_scale: Vector2 = world_area.size / pixel_size
	if is_instance_valid(world.health_feedback):
		world.health_feedback.set_display_scale(Vector2.ONE / surface_scale)
	if render_surface.size != pixel_size:
		render_surface.size = pixel_size
	if render_surface.scale != surface_scale:
		render_surface.scale = surface_scale

#endregion
