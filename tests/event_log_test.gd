class_name EventLogTest
extends Node

const UI: PackedScene = preload("res://ui/dungeon_ui/dungeon_ui.tscn")


func _fixture() -> DungeonUi:
	Game.create_character("Héroe [color=red]literal[/color]", 5, 1)
	Game.dungeon_id = 1
	var ui: DungeonUi = UI.instantiate() as DungeonUi
	get_tree().root.add_child(ui)
	ui.world.player.set_process(false)
	return ui


func _last(ui: DungeonUi) -> RichTextLabel:
	return ui.logs_container.get_child(ui.logs_container.get_child_count() - 1) as RichTextLabel


func test_bbcode_colors_preserve_literal_names_and_real_faces() -> void:
	var label: RichTextLabel = RichTextLabel.new()
	label.bbcode_enabled = true
	label.text = Log.paint("Héroe [color=red]literal[/color]", Log.BLUE)
	assert(label.get_parsed_text() == "Héroe [color=red]literal[/color]")
	assert(label.text.contains(Log.BLUE))
	label.text = Log.dice([2, 5])
	assert(label.get_parsed_text() == "2 + 5")
	label.free()


func test_start_message_and_hud_refreshes_do_not_duplicate_events() -> void:
	var ui: DungeonUi = _fixture()
	assert(_last(ui).get_parsed_text().contains("mazmorra 1"))
	assert(_last(ui).get_parsed_text().contains("Héroe [color=red]literal[/color]"))
	assert(not _last(ui).get_parsed_text().contains("hola2"))
	var before: int = ui.logs_container.get_child_count()
	for iteration: int in range(3):
		ui.player_hud._refresh()
		ui.room_hud._refresh()
		Game.events.stats_changed.emit()
		Game.events.inventory_changed.emit()
	assert(ui.logs_container.get_child_count() == before)
	Log.info(Log.paint("Aviso de prueba", Log.GOLD))
	assert(ui.logs_container.get_child_count() == before + 1)
	assert(_last(ui).bbcode_enabled and _last(ui).get_parsed_text() == "Aviso de prueba")
	await _dispose(ui)


func test_combat_reports_exact_faces_totals_damage_and_victory() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var enemy: MonsterCatalog.MonsterDefinition = MonsterCatalog.get_by_index(1)
	player._encounter_cell = player.current_cell
	player.current_cell.monster = enemy
	player.combat.begin(enemy)
	assert(_last(ui).get_parsed_text().contains("Combate contra Golem"))
	var before: int = ui.logs_container.get_child_count()
	player.combat.resolve_round([6, 3], [1, 2])
	assert(ui.logs_container.get_child_count() == before + 2)
	var dice_line: RichTextLabel = ui.logs_container.get_child(before) as RichTextLabel
	assert(dice_line.get_parsed_text().contains("Tú: 6 + 3 + 2 = 11"))
	assert(dice_line.get_parsed_text().contains("Golem: 1 + 2 + 2 = 5"))
	assert(dice_line.text.contains(Log.BLUE) and dice_line.text.contains(Log.RED))
	assert(_last(ui).get_parsed_text().contains("infliges 6 de daño") and _last(ui).text.contains(Log.GREEN))
	before = ui.logs_container.get_child_count()
	ui.room_hud._refresh()
	player.combat.changed.emit()
	assert(ui.logs_container.get_child_count() == before)
	player.combat.resolve_round([6, 6], [1, 1])
	assert(_last(ui).get_parsed_text() == "Victoria: derrotas a Golem.")
	assert(_last(ui).text.contains(Log.GREEN) and _last(ui).text.contains(Log.GOLD))
	await _dispose(ui)


func test_equipment_drop_and_pickup_log_only_actual_actions() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	var before: int = ui.logs_container.get_child_count()
	assert(Game.equip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ui.logs_container.get_child_count() == before + 1)
	assert(_last(ui).get_parsed_text() == "Equipas Espada aguijón.")
	Game.events.equipment_changed.emit()
	assert(ui.logs_container.get_child_count() == before + 1)
	assert(Game.unequip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(_last(ui).get_parsed_text() == "Desequipas Espada aguijón.")
	before = ui.logs_container.get_child_count()
	assert(Game.unequip_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ui.logs_container.get_child_count() == before)
	assert(player.drop_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ui.logs_container.get_child_count() == before + 1)
	assert(_last(ui).get_parsed_text().contains("Has dejado Espada aguijón"))
	assert(player.pick_up_room_object(ObjectCatalog.Objects.STING_SWORD))
	assert(_last(ui).get_parsed_text().contains("Has recogido Espada aguijón") and _last(ui).text.contains(Log.GREEN))
	before = ui.logs_container.get_child_count()
	assert(not player.pick_up_room_object(ObjectCatalog.Objects.STING_SWORD))
	assert(ui.logs_container.get_child_count() == before)
	await _dispose(ui)


func test_treasure_coordinates_and_environment_damage_use_colored_events() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	player.current_cell.room_content = RoomCatalog.RoomContent.TREASSURE
	assert(player.open_chest())
	var before: int = ui.logs_container.get_child_count()
	ui.player_dice_tray._stop_pending()
	ui.player_dice_tray.roller.rolling = false
	ui.player_dice_tray.state = DiceTray.State.READY
	var faces: Array[int] = [6, 5]
	ui.player_dice_tray.result_ready.emit(faces)
	var dice_line: RichTextLabel = ui.logs_container.get_child(before) as RichTextLabel
	assert(dice_line.get_parsed_text() == "Cofre · 2d6: fila 6, columna 5.")
	assert(dice_line.text.contains(Log.BLUE) and dice_line.text.contains(Log.GOLD))
	assert(_last(ui).get_parsed_text().contains("Gran hacha de acero ha caído en la sala"))
	var health: int = player.combat.health
	player.combat.apply_environment_damage(3, "Gas: recibes 3 de daño.")
	assert(player.combat.health == health - 3)
	assert(_last(ui).get_parsed_text().contains("Gas: recibes 3 de daño") and _last(ui).text.contains(Log.RED))
	await _dispose(ui)


func _dispose(ui: DungeonUi) -> void:
	ui.free()
	get_tree().paused = false
	await get_tree().create_timer(0.7).timeout
	var music: MusicDirector = get_node("/root/Music") as MusicDirector
	for child: Node in music.get_children():
		(child as AudioStreamPlayer).stop()
