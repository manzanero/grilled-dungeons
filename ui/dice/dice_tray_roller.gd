class_name DiceTrayRoller
extends DiceRoller
## Adapter over the existing addon; the addon itself remains unchanged.

func clear_dices() -> void:
	# The addon's rebuild detaches old dice without freeing them.
	for die: Dice in dices:
		die.free()
	dices.clear()


func configure_for_count(count: int) -> void:
	var required: Vector3 = Vector3(10, 12, 7)
	if count > 4:
		var columns: int = ceili(sqrt(float(count)))
		var rows: int = ceili(float(count) / float(columns))
		required.x = maxf(required.x, float(columns) * (Dice.dice_size + 0.6) + 1.0)
		required.z = maxf(required.z, float(rows) * (Dice.dice_size + 0.6) + 1.0)
	if not roller_size.is_equal_approx(required):
		# The addon's box automatically refocuses its camera when resized.
		roller_size = required


func reposition_dices() -> void:
	if dices.size() <= 4:
		super.reposition_dices()
		return
	var columns: int = ceili(sqrt(float(dices.size())))
	var rows: int = ceili(float(dices.size()) / float(columns))
	for index: int in range(dices.size()):
		var row: int = floori(float(index) / float(columns))
		var column: int = index % columns
		var row_columns: int = mini(columns, dices.size() - row * columns)
		var die: Dice = dices[index] as Dice
		die.original_position = Vector3((float(column) - float(row_columns - 1) * 0.5) * (Dice.dice_size + 0.6), launch_height, (float(row) - float(rows - 1) * 0.5) * (Dice.dice_size + 0.6))
		die.position = die.original_position


func park_dice() -> void:
	rolling = false
	result.clear()
	for die: Dice in dices:
		die.rolling = false
		die.freeze = true
		die.sleeping = true
		die.linear_velocity = Vector3.ZERO
		die.angular_velocity = Vector3.ZERO
		die.position = Vector3(die.original_position.x, 1.05, die.original_position.z)
		die.rotation = Vector3.ZERO
		die.dehighlight()
		die.reset_physics_interpolation()


func reroll_one(values: Array[int], selected: int) -> void:
	rolling = true
	result.clear()
	for index: int in range(dices.size()):
		var die: Dice = dices[index] as Dice
		die.rolling = false
		die.freeze = true
		die.sleeping = true
		if index != selected:
			result[die.name] = values[index]
	var chosen: Dice = dices[selected] as Dice
	chosen.stop()
	chosen.roll()
	roll_started.emit()


func closest_visible_faces() -> Array[int]:
	var values: Array[int] = []
	for die: Dice in dices:
		if result.has(die.name):
			values.append(int(result[die.name]))
			continue
		var highest: float = -INF
		var chosen: int = 1
		for face: int in die.sides:
			var normal: Vector3 = die.global_transform.basis * (die.sides[face] as Vector3)
			if normal.y > highest:
				highest = normal.y
				chosen = face
		values.append(chosen)
	return values


func recover_current_faces() -> void:
	# Keep already-settled faces and choose the nearest up-facing side for a stuck die.
	# No hidden reroll: replace stuck bodies, then visibly align these same faces.
	var values: Array[int] = closest_visible_faces()
	rolling = false
	reload_dices()
	park_dice()
	show_faces(values)
