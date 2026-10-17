class_name RoomCard
extends PanelContainer

@onready var roll_label: Label = $P/RollLabel
@onready var room_texture_rect: TextureRect = %RoomTextureRect
@onready var content_texture_rect: TextureRect = %ContentTextureRect
@onready var effects: HBoxContainer = %Effects
@onready var damage_panel: Control = %DamagePanel
@onready var probability_label: Label = %ProbabilityLabel
@onready var damage_label: Label = %DamageLabel
@onready var use_check_1_panel: PanelContainer = %UseCheck1Panel
@onready var use_check_1_label: Label = %UseCheck1Label
@onready var use_check_2_panel: PanelContainer = %UseCheck2Panel
@onready var use_check_2_label: Label = %UseCheck2Label
@onready var use_check_3_panel: PanelContainer = %UseCheck3Panel
@onready var use_check_3_label: Label = %UseCheck3Label


var room_roll: int = 2:
	set(value):
		room_roll = clampi(value, 2, 12)
		if is_instance_valid(roll_label):
			roll_label.text = str(room_roll)

var room_texture_path := "":
	set(value):
		room_texture_path = value
		room_texture_rect.texture = load(room_texture_path)

var room_content: RoomCatalog.RoomContent = RoomCatalog.RoomContent.EMPTY:
	set(value):
		room_content = value
		content_texture_rect.visible = true
		effects.visible = true
		probability_label.text = "🎲1-2"
		damage_panel.visible = true
		damage_label.text = "1"
		match room_content:
			RoomCatalog.RoomContent.EMPTY:
				content_texture_rect.visible = false
				effects.visible = false
			RoomCatalog.RoomContent.MONSTER:
				content_texture_rect.texture = load("res://resources/ui/monster.png")
				probability_label.text = "🎲🎲"
				damage_panel.visible = false
			RoomCatalog.RoomContent.SPRING_TRAP:
				content_texture_rect.texture = load("res://resources/ui/cepo.png")
			RoomCatalog.RoomContent.SPEAR_TRAP:
				content_texture_rect.texture = load("res://resources/ui/spears.png")
				damage_label.text = "2"
			RoomCatalog.RoomContent.BLADE_TRAP:
				content_texture_rect.texture = load("res://resources/ui/blades.png")
				damage_label.text = "3"
			RoomCatalog.RoomContent.FIRE_TRAP:
				content_texture_rect.texture = load("res://resources/ui/fire.png")
				damage_label.text = "4"
			RoomCatalog.RoomContent.GAS_HAZARD:
				content_texture_rect.texture = load("res://resources/ui/gas.png")
				probability_label.text = ""
			RoomCatalog.RoomContent.ACID_FOG_HAZARD:
				content_texture_rect.texture = load("res://resources/ui/acid.png")
				probability_label.text = ""
				damage_label.text = "2"
			RoomCatalog.RoomContent.PIT:
				content_texture_rect.texture = load("res://resources/ui/pit.png")
				probability_label.text = "∞"
			RoomCatalog.RoomContent.TREASSURE:
				content_texture_rect.texture = load("res://resources/ui/chest.png")
				effects.visible = false
			RoomCatalog.RoomContent.HEALING_POOL:
				content_texture_rect.texture = load("res://resources/ui/pool.png")
				effects.visible = false
		
var room_count := 0:
	set(value):
		room_count = value
		use_check_1_panel.visible = room_count >= 1
		use_check_2_panel.visible = room_count >= 2
		use_check_3_panel.visible = room_count >= 3

var room_used := 0:
	set(value):
		room_used = value
		_update_uses()

var room_consumed := 0:
	set(value):
		room_consumed = value
		_update_uses()


const use_color := Color(0.522, 0.459, 0.055)
const kill_color := Color(0.439, 0.027, 0.027)

func _update_uses() -> void:
	use_check_1_label.text = ""
	use_check_2_label.text = ""
	use_check_3_label.text = ""
	if room_used >= 1:
		use_check_1_label.text = "/"
		use_check_1_label.add_theme_color_override("font_color", use_color)
	if room_used >= 2:
		use_check_2_label.text = "/"
		use_check_2_label.add_theme_color_override("font_color", use_color)
	if room_used >= 3:
		use_check_3_label.text = "/"
		use_check_3_label.add_theme_color_override("font_color", use_color)
	if room_consumed >= 1:
		use_check_1_label.text = "X"
		use_check_1_label.add_theme_color_override("font_color", kill_color)
	if room_consumed >= 2:
		use_check_2_label.text = "X"
		use_check_2_label.add_theme_color_override("font_color", kill_color)
	if room_consumed >= 3:
		use_check_3_label.text = "X"
		use_check_3_label.add_theme_color_override("font_color", kill_color)
		
		
func _ready() -> void:
	use_check_1_label.text = ""
	use_check_2_label.text = ""
	use_check_3_label.text = ""
	room_roll = get_index() + 2
