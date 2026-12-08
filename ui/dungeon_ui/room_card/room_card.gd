class_name RoomCard
extends PanelContainer

@onready var roll_label: Label = %RollLabel
@onready var room_texture_rect: TextureRect = %RoomTextureRect
@onready var content_texture_rect: TextureRect = %ContentTextureRect
@onready var effects: HBoxContainer = %Effects
@onready var damage_panel: Control = %DamagePanel
@onready var probability_label: Label = %ProbabilityLabel
@onready var damage_label: Label = %DamageLabel
@onready var use_check_1_panel: Control = %UseCheck1Panel
@onready var use_check_1_label: Label = %UseCheck1Label
@onready var use_check_2_panel: Control = %UseCheck2Panel
@onready var use_check_2_label: Label = %UseCheck2Label
@onready var use_check_3_panel: Control = %UseCheck3Panel
@onready var use_check_3_label: Label = %UseCheck3Label


var room_roll: int = 2:
	set(value):
		room_roll = clampi(value, 2, 12)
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
		probability_label.text = "d6 1-2"
		damage_panel.visible = true
		damage_label.text = "1"
		content_texture_rect.texture = RoomCatalog.get_content_texture(room_content)
		match room_content:
			RoomCatalog.RoomContent.EMPTY:
				content_texture_rect.visible = false
				effects.visible = false
			RoomCatalog.RoomContent.MONSTER:
				probability_label.text = "2d6"
				damage_panel.visible = false
			RoomCatalog.RoomContent.SPEAR_TRAP:
				damage_label.text = "2"
			RoomCatalog.RoomContent.BLADE_TRAP:
				damage_label.text = "3"
			RoomCatalog.RoomContent.FIRE_TRAP:
				damage_label.text = "4"
			RoomCatalog.RoomContent.GAS_HAZARD:
				probability_label.text = ""
			RoomCatalog.RoomContent.ACID_FOG_HAZARD:
				probability_label.text = ""
				damage_label.text = "2"
			RoomCatalog.RoomContent.PIT:
				damage_label.text = "∞"
			RoomCatalog.RoomContent.VINES:
				probability_label.text = ""
				damage_label.text = "1d6"
			RoomCatalog.RoomContent.TREASSURE, RoomCatalog.RoomContent.HEALING_POOL:
				effects.visible = false
		
var room_count := 0:
	set(value):
		room_count = value
		_update_uses()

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
	var slots: int = maxi(room_count, 0)
	use_check_1_panel.visible = slots >= 1
	use_check_2_panel.visible = slots >= 2
	use_check_3_panel.visible = slots >= 3
	tooltip_text = "Apariciones: %d · Consumidas: %d" % [room_used, room_consumed]
	use_check_1_label.text = ""
	use_check_2_label.text = ""
	use_check_3_label.text = ""
	if room_count == 0:
		tooltip_text = "Habitación ilimitada"
		return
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
