class_name RoomCardsMetadataTest
extends SceneTree

const UI = preload("res://ui/dungeon_ui/dungeon_ui.gd")
const CARD = preload("res://ui/dungeon_ui/room_card/room_card.tscn")
const DEFINITION = preload("res://data/dungeon_definition.gd")

func _init() -> void:
	_check.call_deferred()

func _check() -> void:
	var ui: UI = UI.new()
	var cards: HBoxContainer = HBoxContainer.new()
	root.add_child(cards)
	ui.room_cards = cards
	for roll: int in range(2, 13):
		var card: RoomCard = CARD.instantiate() as RoomCard
		card.name = "RoomCard%d" % roll
		cards.add_child(card)
	var metadata: Dictionary = DEFINITION.load_dungeon(1)
	ui._on_start_rooms(metadata.rooms)
	for roll: int in range(2, 13):
		var card: RoomCard = cards.get_node("RoomCard%d" % roll) as RoomCard
		var entry: Dictionary = metadata.rooms[roll]
		assert(card.room_roll == roll)
		assert((card.get_node("P/RollLabel") as Label).text == str(roll))
		assert(card.room_content == int(entry.content))
		assert(card.room_count == int(entry.count))
		assert(card.room_texture_rect.texture != null)
		assert(card.room_used == 0)
	var world: World = World.new()
	var level: Level = Level.new()
	world.level = level
	level.metadata = metadata
	ui.world = world
	var construction: DungeonConstruction = DungeonConstruction.new()
	construction.cell_built.connect(ui._on_room_built)
	metadata.rooms[10]["used"] = 1
	construction.cell_built.emit(null)
	var limited: RoomCard = cards.get_node("RoomCard10") as RoomCard
	assert(limited.room_used == 1)
	assert(limited.use_check_1_label.text == "/")
	assert(limited.use_check_2_label.text == "")
	assert(limited.use_check_2_panel.visible)
	metadata.rooms[10]["used"] = 2
	construction.cell_built.emit(null)
	assert(limited.use_check_2_label.text == "/")
	metadata.rooms[10]["used"] = 0
	construction.cell_built.emit(null)
	assert(limited.use_check_1_label.text == "")
	assert(limited.use_check_2_label.text == "")
	assert(not (cards.get_node("RoomCard2") as RoomCard).use_check_1_panel.visible)
	construction.free()
	level.free()
	world.free()
	ui.free()
	cards.free()
	print("PASS: 11 room cards from real metadata; textures, content, rolls, counts and construction-triggered usage updates")
	quit()
