class_name PlayerHud
extends PanelContainer

const OBJECT_CARD: PackedScene = preload("res://ui/dungeon_ui/item_card/item_card.tscn")
const SESSION = preload("res://data/game_session.gd")
const DETAILS_SCENE: PackedScene = preload("res://ui/dungeon_ui/item_card/object_details.tscn")
const ABILITY_DETAILS_SCENE: PackedScene = preload("res://ui/dungeon_ui/ability_details.tscn")
const ABILITY_HOLD_SECONDS = 0.5
const EQUIP_SOUND: AudioStream = preload("res://resources/sounds/equip.mp3")
const UNEQUIP_SOUND: AudioStream = preload("res://resources/sounds/unequip.mp3")

const CHARACTER_TEXTURES: Array[Texture2D] = [
	preload("res://resources/ui/archetypes/0_gnome.png"),
	preload("res://resources/ui/archetypes/1_halfling.png"),
	preload("res://resources/ui/archetypes/2_dwarf.png"),
	preload("res://resources/ui/archetypes/3_dwarf_eng.png"),
	preload("res://resources/ui/archetypes/4_elf.png"),
	preload("res://resources/ui/archetypes/5_human.png"),
	preload("res://resources/ui/archetypes/6_elf_mage.png"),
	preload("res://resources/ui/archetypes/7_orc.png"),
	preload("res://resources/ui/archetypes/8_human_mage.png"),
	preload("res://resources/ui/archetypes/9_faery.png"),
	preload("res://resources/ui/archetypes/10_minotaurus.png"),
]

var equipment_sound: AudioStreamPlayer
var object_details: ObjectDetails
var ability_details: ArchetypeAbilityDetails
var _character_hold_timer: Timer
var _character_holding: bool = false
var _character_suppress_click: bool = false

@onready var character_button: Button = $M/V/H/CharacterCard/ActivationButton

var player: Player
var ranged_attack: RangedAttack
var construction: DungeonConstruction
var _inventory_cards: Array[ObjectCard] = []

@onready var bears_card: ObjectCard = %BearsCard
@onready var ring_card: ObjectCard = %RingCard

@onready var inventory_container: HFlowContainer = %InventoryContainer

@onready var name_label: Label = %NameLabel
@onready var archetype_label: Label = %ArchetypeLabel
@onready var character_texture_rect: TextureRect = %CharacterTextureRect

@onready var health_bar: ProgressBar = %HealthBar
@onready var current_health_label: Label = %CurrentHealthLabel
@onready var max_health_label: Label = %MaxHealthLabel
@onready var bonus_label: Label = %BonusLabel
@onready var armor_label: Label = %ArmorLabel

@onready var hand_1_activated_panel: Panel = %Hand1ActivatedPanel
@onready var hand_2_activated_panel: Panel = %Hand2ActivatedPanel
@onready var armor_activated_panel: Panel = %ArmorActivatedPanel
@onready var shoes_activated_panel: Panel = %ShoesActivatedPanel


func _ready() -> void:
	equipment_sound = AudioStreamPlayer.new()
	equipment_sound.bus = PlayerPreferences.EFFECTS
	equipment_sound.name = "EquipmentSound"
	equipment_sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(equipment_sound)
	object_details = DETAILS_SCENE.instantiate() as ObjectDetails
	add_child(object_details)
	ability_details = ABILITY_DETAILS_SCENE.instantiate() as ArchetypeAbilityDetails
	add_child(ability_details)
	_character_hold_timer = Timer.new()
	_character_hold_timer.name = "AbilityInspectionHoldTimer"
	_character_hold_timer.one_shot = true
	_character_hold_timer.wait_time = ABILITY_HOLD_SECONDS
	# Expire safely even if another modal pauses the world mid-press.
	_character_hold_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_character_hold_timer)
	_character_hold_timer.timeout.connect(_on_character_hold_timeout)
	character_button.gui_input.connect(_on_character_gui_input)
	character_button.pressed.connect(_on_character_pressed)
	character_button.mouse_exited.connect(_cancel_character_hold)
	for child: ObjectCard in inventory_container.get_children():
		_inventory_cards.append(child)
		child.equipped.connect(_on_object_equipped)
		child.inspection_requested.connect(_on_inspection_requested)
		
	bears_card.inspection_only = true
	bears_card.initialize(ObjectCatalog.Objects.LOYAL_BEAR)
	bears_card.inspection_requested.connect(_on_inspection_requested)
	ring_card.inspection_only = true
	ring_card.initialize(ObjectCatalog.Objects.RING)
	ring_card.inspection_requested.connect(_on_inspection_requested)
	ring_card.passive_clicked.connect(_on_ring_clicked)
	Game.events.stats_changed.connect(_refresh_stats)
	Game.events.inventory_changed.connect(_refresh)
	Game.events.equipment_changed.connect(_on_equipment_changed)


func _on_character_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_action_pressed("ui_accept"):
		_character_suppress_click = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.canceled and not get_tree().paused:
			_character_suppress_click = false
			_character_holding = true
			_character_hold_timer.start()
		else:
			_cancel_character_hold()


func _cancel_character_hold() -> void:
	_character_holding = false
	if is_instance_valid(_character_hold_timer):
		_character_hold_timer.stop()


func _on_character_hold_timeout() -> void:
	if not _character_holding:
		return
	_cancel_character_hold()
	_character_suppress_click = true
	# The details window captures release; clear the old physical/toggle press.
	character_button.disabled = true
	character_button.disabled = false
	character_button.set_pressed_no_signal(false)
	if get_tree().paused or not is_visible_in_tree() or not is_instance_valid(player) or player.is_dead or player.is_completed:
		return
	ability_details.show_ability(str(Game.character.get("ability_name", "Habilidad")), str(Game.character.ability), character_texture_rect.texture)


func _on_character_pressed() -> void:
	_cancel_character_hold()
	character_button.set_pressed_no_signal(false)
	if _character_suppress_click or get_tree().paused or not is_visible_in_tree():
		return
	if not is_instance_valid(player) or player.is_dead or player.is_completed:
		Log.reject(Log.paint("No puedes usar una habilidad sin un personaje activo.", Log.GOLD))
		return
	if int(Game.character.archetype) == 0:
		Log.reject(Log.paint("Sartén: habilidad pasiva. El +1 al bono base de combate ya está aplicado; no necesita activación.", Log.GOLD))
		return
	if int(Game.character.archetype) == 1:
		player.drink_beer_flask()
		return
	if int(Game.character.archetype) == 2:
		player.use_brewer_fury()
		return
	if int(Game.character.archetype) == 3:
		if is_instance_valid(construction):
			construction.use_engineer_reroll()
		else:
			Log.reject(Log.paint("Solo puedes repetir el camino en modo preview.", Log.GOLD))
		return
	if int(Game.character.archetype) == 4:
		Log.reject(Log.paint("Arquero: habilidad pasiva. El +2 de daño con Arco y Arco élfico se aplica automáticamente; no necesita activación.", Log.GOLD))
		return
	if int(Game.character.archetype) == 5:
		player.use_war_cry()
		return
	if int(Game.character.archetype) == 6:
		if is_instance_valid(ranged_attack):
			ranged_attack.try_sorceress_bolt()
		else:
			Log.reject(Log.paint("El sistema de descargas no está preparado.", Log.GOLD))
		return
	if int(Game.character.archetype) == 7:
		Log.reject(Log.paint("Piel de piedra: habilidad pasiva. El +1 de armadura ya está aplicado; no necesita activación. El Ogro no puede lanzar hechizos.", Log.GOLD))
		return
	if int(Game.character.archetype) == 8:
		Log.reject(Log.paint("Mago: el hechizo se elige automáticamente al empezar la mazmorra. El retrato no concede más hechizos.", Log.GOLD))
		return
	if int(Game.character.archetype) == 9:
		Log.reject(Log.paint("Hada: evitas cepos, lanzas, cuchillas, fuego y hoyos al volar. Para escapar de cualquier monstruo sin perder salud ni sacrificar al Oso, retrocede durante el combate.", Log.GOLD))
		return
	if int(Game.character.archetype) == 10:
		if is_instance_valid(ranged_attack):
			ranged_attack.try_minotaur_charge()
		else:
			Log.reject(Log.paint("El sistema de embestida no está preparado.", Log.GOLD))
		return
	Log.reject(Log.paint("La habilidad de este arquetipo todavía no está implementada.", Log.GOLD))


func _on_ring_clicked() -> void:
	if ring_card.is_visible_in_tree() and not get_tree().paused and Game.has_object(ObjectCatalog.Objects.RING):
		Log.reject(Log.paint("El anillo no se activa. Ya puedes combatir al dragón.", Log.GOLD))


func _on_inspection_requested(index: int) -> void:
	if not get_tree().paused:
		object_details.show_object(index)


func _on_object_equipped(index: int, is_equipped: bool) -> void:
	# Recheck at activation time, not only when the button was last drawn.
	var preview_attack: bool = is_instance_valid(ranged_attack) and ranged_attack.can_activate_from_preview(index)
	if not is_instance_valid(player) or (not Game.can_change_equipment() and not preview_attack):
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.VAMPIRE_FANGS:
		Log.reject(Log.paint("Colmillos de vampiro: efecto pasivo. Recuperas 1 de salud al derrotar un monstruo; no necesitan activación.", Log.GOLD))
		_refresh_inventory()
		return
	var spell_reason: String = Game.spell_rejection_reason(index)
	if not spell_reason.is_empty():
		Log.reject(Log.paint(spell_reason, Log.GOLD))
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.TELEPORT_CRYSTAL:
		if is_instance_valid(ranged_attack) and is_instance_valid(ranged_attack.selection):
			ranged_attack.selection.use_teleport_crystal()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.MAGIC_MAP:
		if is_instance_valid(ranged_attack) and is_instance_valid(ranged_attack.selection):
			ranged_attack.selection.use_magic_map()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.INVISIBILITY_CLOAK:
		if is_instance_valid(player.invisibility_cloak):
			player.invisibility_cloak.try_use()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.HEALTH_POTION:
		if is_instance_valid(player.health_potion):
			player.health_potion.try_use()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.DRAGON_SCENT_POTION:
		player.drink_dragon_scent_potion()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.FURY_POTION:
		player.drink_fury_potion()
		_refresh_inventory()
		return
	if index == ObjectCatalog.Objects.STRENGTH_POTION:
		player.drink_strength_potion()
		_refresh_inventory()
		return
	var definition: ObjectCatalog.ObjectDefinition = ObjectCatalog.get_object_by_index(index)
	var equipment_before: Dictionary = Game.character.equipment.duplicate()
	if definition != null and definition.use_range > 0:
		if is_instance_valid(ranged_attack) and ranged_attack.try_use(index):
			if not definition.is_magic:
				_play_equipment_change(equipment_before, true)
		_refresh_inventory()
		return
	var accepted: bool = Game.equip_object(index) if is_equipped else Game.unequip_object(index)
	if accepted:
		_play_equipment_change(equipment_before, is_equipped)
	_refresh_inventory()


func _play_equipment_change(before: Dictionary, equipping: bool) -> void:
	# UI intent alone isn't success: consumables and no-op changes stay silent.
	# Automatic hand restoration, drops and other backend updates don't enter here.
	if before == Game.character.equipment:
		return
	equipment_sound.stream = EQUIP_SOUND if equipping else UNEQUIP_SOUND
	equipment_sound.volume_db = -8.0 if equipping else 0.0
	equipment_sound.play()


func _process(_delta: float) -> void:
	_refresh_equipment_access()


func _refresh_equipment_access() -> void:
	if not is_visible_in_tree() or get_tree().paused or (is_instance_valid(player) and (player.is_dead or player.is_completed)):
		if _character_holding:
			_cancel_character_hold()
			_character_suppress_click = true
		ability_details.close_details()
	var blocked: bool = not is_instance_valid(player) or not Game.can_change_equipment()
	for card: ObjectCard in _inventory_cards:
		var preview_attack: bool = is_instance_valid(ranged_attack) and ranged_attack.can_activate_from_preview(card.object_index)
		card.set_activation_locked(blocked and not preview_attack)
	bears_card.set_activation_locked(blocked)
	ring_card.set_activation_locked(blocked)


func _on_equipment_changed():
	var equipment_data: Dictionary = Game.character.equipment
	hand_1_activated_panel.visible = "hand_1" in equipment_data
	hand_2_activated_panel.visible = "hand_2" in equipment_data
	armor_activated_panel.visible = "armor" in equipment_data
	shoes_activated_panel.visible = "shoes" in equipment_data
	_refresh_inventory()
	

func bind_player(new_player: Player, new_ranged_attack: RangedAttack = null, new_construction: DungeonConstruction = null) -> void:
	construction = new_construction
	if is_instance_valid(player):
		if player.construction_state_changed.is_connected(_refresh_equipment_access):
			player.construction_state_changed.disconnect(_refresh_equipment_access)
		if player.movement_state_changed.is_connected(_refresh_equipment_access):
			player.movement_state_changed.disconnect(_refresh_equipment_access)
		if player.combat.changed.is_connected(_refresh_equipment_access):
			player.combat.changed.disconnect(_refresh_equipment_access)
	player = new_player
	player.construction_state_changed.connect(_refresh_equipment_access)
	player.movement_state_changed.connect(_refresh_equipment_access)
	player.combat.changed.connect(_refresh_equipment_access)
	ranged_attack = new_ranged_attack
	object_details.bind_player(player)
	_refresh()


func _refresh() -> void:
	_refresh_stats() 
	_refresh_inventory()
	

func _refresh_stats() -> void:
	var character: Dictionary = Game.character
	name_label.text = character.name
	archetype_label.text = character.archetype_name
	(%AbilityLabel as Label).text = str(character.get("ability_name", ""))
	var archetype_index: int = int(character.get("archetype", -1))
	character_texture_rect.texture = CHARACTER_TEXTURES[archetype_index] if archetype_index >= 0 and archetype_index < CHARACTER_TEXTURES.size() else null
	current_health_label.text = str(character.health)
	max_health_label.text = str(character.max_health)
	health_bar.max_value = character.max_health
	health_bar.value = character.health
	var combat_bonus: int = player.combat.player_bonus if is_instance_valid(player) else int(character.base_bonus) + int(character.bonus)
	bonus_label.text = str(combat_bonus + int(character.temp_bonus))
	armor_label.text = str(Game.total_armor())
	
	
func _refresh_inventory() -> void:
	ring_card.visible = Game.has_object(ObjectCatalog.Objects.RING)
	$M/V/H3/RingContainer/TextureRect.visible = not ring_card.visible
	bears_card.visible = Game.has_object(ObjectCatalog.Objects.LOYAL_BEAR)
	for card_index: int in range(8):
		var card := _inventory_cards[card_index]
		if card_index < Game.character.inventory.size():
			card.show()
			
			var object_index: ObjectCatalog.Objects = Game.character.inventory[card_index]
			card.initialize(object_index, _is_equipped(object_index))
		
		else:
			card.hide()
	_refresh_equipment_access()


func _is_equipped(index: ObjectCatalog.Objects):
	var equipment: Dictionary = Game.character.equipment
	for equipment_key: String in equipment:
		if equipment[equipment_key] == index:
			return true
	return false
	
