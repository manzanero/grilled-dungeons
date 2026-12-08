class_name MonsterCard
extends PanelContainer

@onready var monster_name_label: Label = %MonsterNameLabel
@onready var monster_health_label: Label = %MonsterHealthLabel
@onready var monster_damage_label: Label = %MonsterDamageLabel
@onready var roll_label: Label = %RollLabel
@onready var monster_texture_rect: TextureRect = %MonsterTextureRect
@onready var use_check_1_panel: Control = %UseCheck1Panel
@onready var use_check_1_label: Label = %UseCheck1Label
@onready var use_check_2_panel: Control = %UseCheck2Panel
@onready var use_check_2_label: Label = %UseCheck2Label
@onready var use_check_3_panel: Control = %UseCheck3Panel
@onready var use_check_3_label: Label = %UseCheck3Label


var monster_name := "":
	set(value):
		monster_name = value
		monster_name_label.text = monster_name

var monster_health := 1:
	set(value):
		monster_health = value
		monster_health_label.text = str(monster_health)

var monster_dice := 1:
	set(value):
		monster_dice = value
		monster_damage_label.text = "%sd6 + %s" % [monster_dice, monster_bonus]

var monster_bonus := 1:
	set(value):
		monster_bonus = value
		monster_damage_label.text = "%sd6 + %s" % [monster_dice, monster_bonus]

var monster_roll := 2:
	set(value):
		monster_roll = value
		roll_label.text = str(monster_roll)

var monster_texture_path := "":
	set(value):
		monster_texture_path = value
		monster_texture_rect.texture = load(monster_texture_path)
		
var monster_count := 1:
	set(value):
		monster_count = value
		_update_uses()

var monster_used := 0:
	set(value):
		monster_used = value
		_update_uses()

var monster_killed := 0:
	set(value):
		monster_killed = value
		_update_uses()
		
const use_color := Color(0.522, 0.459, 0.055)
const kill_color := Color(0.439, 0.027, 0.027)

func _update_uses() -> void:
	var slots: int = monster_count if monster_count > 0 else maxi(1, maxi(monster_used, monster_killed))
	use_check_1_panel.visible = slots >= 1
	use_check_2_panel.visible = slots >= 2
	use_check_3_panel.visible = slots >= 3
	tooltip_text = "Apariciones: %d · Derrotados: %d" % [monster_used, monster_killed]
	use_check_1_label.text = ""
	use_check_2_label.text = ""
	use_check_3_label.text = ""
	if monster_used >= 1:
		use_check_1_label.text = "/"
		use_check_1_label.add_theme_color_override("font_color", use_color)
	if monster_used >= 2:
		use_check_2_label.text = "/"
		use_check_2_label.add_theme_color_override("font_color", use_color)
	if monster_used >= 3:
		use_check_3_label.text = "/"
		use_check_3_label.add_theme_color_override("font_color", use_color)
	if monster_killed >= 1:
		use_check_1_label.text = "X"
		use_check_1_label.add_theme_color_override("font_color", kill_color)
	if monster_killed >= 2:
		use_check_2_label.text = "X"
		use_check_2_label.add_theme_color_override("font_color", kill_color)
	if monster_killed >= 3:
		use_check_3_label.text = "X"
		use_check_3_label.add_theme_color_override("font_color", kill_color)


func _ready() -> void:
	use_check_1_label.text = ""
	use_check_2_label.text = ""
	use_check_3_label.text = ""
	monster_roll = get_index() + 2
