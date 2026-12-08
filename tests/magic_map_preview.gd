class_name MagicMapPreview
extends DungeonUi

var _target: Cell
var _origin: Vector3
var _metadata_before: Dictionary


func _enter_tree() -> void:
	Game.create_character("Prueba del Mapa mágico", 5, 1)
	Game.dungeon_id = 1


func _ready() -> void:
	super._ready()
	Game.character.inventory.clear()
	Game.character.equipment.clear()
	Game.refresh_stats()
	Game.add_object(ObjectCatalog.Objects.MAGIC_MAP)
	player_hud._inventory_cards[0].activation_button.name = "UseMagicMapButton"
	_target = world.level.cells[world.player.grid_position + Vector2i.UP]
	_target.is_exit = false
	_target.has_ring = false
	_target.monster = null
	_target.initialize(0, 0, false, _target.theme)
	_origin = world.player.global_position
	_metadata_before = world.level.metadata.duplicate(true)
	world.selection.changed.connect(_selection_trace)
	Game.events.inventory_changed.connect(_inventory_trace)
	get_tree().create_timer(1.2).timeout.connect(_position_trace)


func _position_trace() -> void:
	var point: Vector2 = render_surface.get_global_transform_with_canvas() * world.camera.camera.unproject_position(_target.global_position)
	print("LIVE_MAP_TARGET screen=", point, " grid=", _target.grid_position, " revealed=", _target.is_revealed)


func _selection_trace(cell: Cell) -> void:
	print("LIVE_MAP_SELECTION target=", cell.grid_position if cell != null else Vector2i(-1, -1), " revealed=", _target.is_revealed, " type=", _target.index, " hud=", room_hud.room_name_label.text)


func _inventory_trace() -> void:
	print("LIVE_MAP_USED consumed=", ObjectCatalog.Objects.MAGIC_MAP not in Game.character.inventory, " revealed=", _target.is_revealed, " type=", _target.index, " unmoved=", world.player.global_position == _origin, " quotas_unchanged=", world.level.metadata == _metadata_before, " blue_busy=", player_dice_tray.busy, " red_busy=", enemy_dice_tray.busy)
