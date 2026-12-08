class_name DiceResultFormatPreview
extends Control

const TRAY_SCENE: PackedScene = preload("res://ui/dice/dice_tray.tscn")


func _ready() -> void:
	var titles: Array[String] = ["Combate", "Salas y monstruos", "Objetos", "Trampas / hoyo / huida"]
	var formats: Array[DiceTray.ResultFormat] = [DiceTray.ResultFormat.COMBAT, DiceTray.ResultFormat.SUM, DiceTray.ResultFormat.OBJECT, DiceTray.ResultFormat.RESULT]
	for index: int in range(formats.size()):
		var column: VBoxContainer = VBoxContainer.new()
		$Margin/Trays.add_child(column)
		var title: Label = Label.new()
		title.text = titles[index]
		column.add_child(title)
		var tray: DiceTray = TRAY_SCENE.instantiate() as DiceTray
		tray.custom_minimum_size = Vector2(240, 240)
		column.add_child(tray)
		tray.roll_timeout = 2.0
		tray.hold_seconds = 0.1
		var bonuses: Array[int] = []
		if formats[index] == DiceTray.ResultFormat.COMBAT:
			bonuses.append(2)
		tray.configure_result(formats[index], bonuses)
		tray.result_ready.connect(_report.bind(tray, titles[index]))
		tray.request_roll(1 if formats[index] == DiceTray.ResultFormat.RESULT else 2)


func _report(values: Array[int], tray: DiceTray, title: String) -> void:
	print("LIVE_DICE_FORMAT ", title, " physical=", values, " text=", tray.values_label.get_parsed_text())
