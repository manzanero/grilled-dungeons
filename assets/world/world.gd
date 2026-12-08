class_name World
extends Node3D

signal game_started(game_data)
signal monsters_updated(monsters_data: Dictionary)

const LEVEL_SCENE: PackedScene = preload("res://assets/level/level.tscn")
const PLAYER_SCENE: PackedScene = preload("res://assets/player/player.tscn")
const DEFINITION = preload("res://data/dungeon_definition.gd")
const CONSTRUCTION = preload("res://assets/world/dungeon_construction.gd")
const SELECTION = preload("res://assets/world/cell_selection.gd")
const RANGED_ATTACK = preload("res://assets/world/ranged_attack.gd")

var health_feedback: HealthFeedback
var combat_impact: CombatImpact
var combat_announcements: CombatAnnouncements
var action_sounds: ActionSounds
var ranged_attack: RangedAttack
var selection: CellSelection
var construction: DungeonConstruction
var player: Player
var level: Level
var hud: CanvasLayer
# Snapshot before the dungeon grants its starting item; used for clean restarts.
var initial_character: Dictionary = {}

@onready var levels_parent: Node3D = $Levels
@onready var camera: Camera = %Camera

func _ready() -> void:
	initial_character = Game.character.duplicate(true)
	level = LEVEL_SCENE.instantiate() as Level
	levels_parent.add_child(level)
	if not level.initialize(Game.dungeon_id, Game.dungeon_variant):
		push_error("No se pudo cargar el mapa %d-%d." % [Game.dungeon_id, Game.dungeon_variant])
		return
		
	camera.level = level
	camera.distance = 22.0
	
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.cell_changed.connect(camera.follow_cell)
	player.encounter_defeated.connect(_on_encounter_defeated)
	player.room_inventory_changed.connect(_on_room_inventory_changed)
	player.initialize(level, level.start_position)
	player.combat.changed.connect(_on_combat_changed)
	_on_combat_changed()
	
	construction = CONSTRUCTION.new()
	add_child(construction)
	construction.initialize(player, level)
	
	selection = SELECTION.new() as CellSelection
	selection.name = "CellSelection"
	add_child(selection)
	selection.initialize(player, level, camera)
	
	ranged_attack = RANGED_ATTACK.new() as RangedAttack
	ranged_attack.name = "RangedAttack"
	add_child(ranged_attack)
	ranged_attack.initialize(player, level, selection)
	ranged_attack.construction = construction
	health_feedback = HealthFeedback.new()
	health_feedback.name = "HealthFeedback"
	add_child(health_feedback)
	health_feedback.bind_world(self)
	combat_impact = CombatImpact.new()
	combat_impact.name = "CombatImpact"
	add_child(combat_impact)
	combat_impact.bind_player(player)
	combat_impact.armor_block_contact.connect(health_feedback.show_armor_block)
	combat_announcements = CombatAnnouncements.new()
	combat_announcements.name = "CombatAnnouncements"
	add_child(combat_announcements)
	combat_announcements.bind_world(self)
	action_sounds = ActionSounds.new()
	action_sounds.name = "ActionSounds"
	add_child(action_sounds)
	action_sounds.bind_world(self)
	
	Game.character.has_ring = false
	Game.character["ring_health_bonus"] = 0
	var starting_item := int(level.metadata.get("starting_item", -1))
	# Treasure entry 0 is a collapse event, not a starting equipment item.
	if starting_item >= 0 and starting_item != ObjectCatalog.Objects.ROCK_TRAP and not Game.has_object(starting_item) and Game.add_object(starting_item):
		Game.try_auto_equip(starting_item)
	
	game_started.emit(level.metadata)


func _on_room_inventory_changed(cell: Cell) -> void:
	# Array append/erase mutate in place, so refresh via the existing gameplay event.
	if is_instance_valid(cell):
		cell.refresh_floor_objects()


func _on_encounter_defeated(cell: Cell) -> void:
	if not level.metadata.monsters.has(cell.monster_roll):
		return
	var entry: Dictionary = level.metadata.monsters[cell.monster_roll]
	entry["killed"] = int(entry.get("killed", 0)) + 1
	monsters_updated.emit(level.metadata.monsters)


func _on_combat_changed() -> void:
	# Music belongs to the game state, not to either HUD's visibility/lifetime.
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	if player.is_dead:
		music.play_defeat()
	elif player.combat.active:
		music.play_combat()
	else:
		music.play_dungeon()
