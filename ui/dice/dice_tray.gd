class_name DiceTray
extends PanelContainer
## Reusable visual pipeline only. No dungeon, character, or combat state is changed.

signal state_changed(state: State)
signal roll_started()
signal dice_settled(values: Array[int])
signal result_ready(values: Array[int])
signal roll_cancelled()
signal roll_failed(reason: String)

enum State { IDLE, ROLLING, GLOWING, HOLDING, READY, FAILED }
enum ResultFormat { COMBAT, SUM, OBJECT, RESULT }
const MAX_DICE = 4
const GLOW_SECONDS = 0.3
const RECOVERY_SECONDS = 1.5
const STATE_TEXT = {
	State.IDLE: "Preparado", State.ROLLING: "Rodando…", State.GLOWING: "Resultado · brillo",
	State.HOLDING: "Leyendo resultado…", State.READY: "Resultado entregado", State.FAILED: "Tirada interrumpida",
}

@export var tray_title: String = "Jugador"
@export var accent: Color = Color(0.35, 0.85, 0.95)
@export var felt_color: Color = Color(0.035, 0.12, 0.16)
@export var dice_color: Color = Color(0.2, 0.48, 1.0)
@export var hold_seconds: float = 0.4
@export var roll_timeout: float = 8.0

var state: State = State.IDLE
var result_format: ResultFormat = ResultFormat.SUM
var last_values: Array[int] = []
var used_recovery: bool = false
var _count: int = 2
var _generation: int = 0
var _glow: Tween
var _result_bonuses: Array[int] = []
var _dice_multiplier: int = 1
var _critical_multiplier: int = 1
var _result_font_size: int = 16
var _resolution_update_queued: bool = false
var _normal_size: Vector2 = Vector2.ZERO
const BONUS_COLOR = "#ffd34d"
const TOTAL_COLOR = "#55dd77"
const SIGN_COLOR = "#ffffff"

var busy: bool:
	get:
		return state in [State.ROLLING, State.GLOWING, State.HOLDING]

@onready var roller: DiceTrayRoller = $Layout/Stage/View/World/Roller
@onready var viewport: SubViewport = $Layout/Stage/View/World
@onready var stage: Control = $Layout/Stage
@onready var render_surface: SubViewportContainer = $Layout/Stage/View
@onready var values_label: RichTextLabel = $Layout/Values
@onready var flash: ColorRect = $Layout/Stage/Flash
@onready var limit_timer: Timer = $RollLimit
@onready var hold_timer: Timer = $Hold
@onready var roll_sound: AudioStreamPlayer = $RollSound


func _ready() -> void:
	_result_font_size = values_label.get_theme_font_size("normal_font_size")
	flash.color = Color(accent.r, accent.g, accent.b, 0.0)
	flash.hide() # No colored rectangle over the transparent background during glow.
	viewport.transparent_bg = true
	var box: CSGBox3D = roller.get_node("RollerBox/CSGBox3D") as CSGBox3D
	box.material = box.material.duplicate()
	box.layers = 0 # Hide only the tray geometry; its collision stays enabled.
	roller.roller_color = felt_color
	roller.roller_size = Vector3(10, 12, 7)
	var world_environment: WorldEnvironment = roller.get_node("RollerBox/WorldEnvironment") as WorldEnvironment
	var environment: Environment = world_environment.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.TRANSPARENT
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.65
	world_environment.environment = environment
	var light: DirectionalLight3D = roller.get_node("RollerBox/DirectionalLight3D") as DirectionalLight3D
	light.light_energy = 1.2
	var fill: OmniLight3D = roller.get_node("RollerBox/OmniLight3D") as OmniLight3D
	fill.light_color = Color.WHITE
	fill.light_energy = 0.25
	
	viewport.size_changed.connect(_on_viewport_resized)
	stage.resized.connect(_queue_resolution_update)
	get_viewport().size_changed.connect(_queue_resolution_update)
	_queue_resolution_update()
	
	roller.roll_finnished.connect(_on_settled)
	limit_timer.timeout.connect(_on_roll_limit)
	hold_timer.timeout.connect(_on_hold_finished)
	_rebuild(_count)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_set_state(State.IDLE)


func prepare_dice(count: int = 2) -> bool:
	# Configure an idle tray for a character/monster without making a roll.
	if not is_node_ready() or busy or count < 1 or count > MAX_DICE:
		return false
		
	_generation += 1
	_count = count
	last_values.clear()
	used_recovery = false
	_rebuild(count)
	values_label.text = ""
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_set_state(State.IDLE)
	return true


func set_result_bonuses(bonuses: Array[int], names: PackedStringArray = []) -> bool:
	return configure_result(ResultFormat.COMBAT if not bonuses.is_empty() else ResultFormat.SUM, bonuses, names)


func configure_result(format: ResultFormat, bonuses: Array[int] = [], names: PackedStringArray = []) -> bool:
	# Presentation only: never change the delivered physical dice or gameplay rules.
	if not is_node_ready() or busy:
		return false
	result_format = format
	_dice_multiplier = 1
	_critical_multiplier = 1
	_result_bonuses.assign(bonuses)
	if format != ResultFormat.COMBAT:
		_result_bonuses.clear()
	if format == ResultFormat.COMBAT and _result_bonuses.is_empty():
		_result_bonuses.append(0)
	match format:
		ResultFormat.COMBAT:
			values_label.tooltip_text = "Dados"
			for index: int in range(_result_bonuses.size()):
				var bonus_name: String = names[index] if index < names.size() else "Bonus"
				values_label.tooltip_text += " + %s (%d)" % [bonus_name, _result_bonuses[index]]
			values_label.tooltip_text += " = total de combate"
		ResultFormat.SUM:
			values_label.tooltip_text = "Dados = resultado, sin bonos."
		ResultFormat.OBJECT:
			values_label.tooltip_text = "Primer dado: fila · segundo dado: columna. Sin sumar ni aplicar bonos."
		ResultFormat.RESULT:
			values_label.tooltip_text = "Resultado de 1d6, sin bonos."
	_refresh_result_text()
	return true


func configure_multipliers(dice_multiplier: int = 1, critical_multiplier: int = 1) -> bool:
	if not is_node_ready() or busy or result_format != ResultFormat.COMBAT or dice_multiplier < 1 or critical_multiplier < 1:
		return false
	_dice_multiplier = dice_multiplier
	_critical_multiplier = critical_multiplier
	if dice_multiplier > 1:
		values_label.tooltip_text += " · Grito de guerra: suma de dados ×%d." % dice_multiplier
	if critical_multiplier > 1:
		values_label.tooltip_text += " · Crítico: todos tus dados iguales, suma ×%d." % critical_multiplier
	_refresh_result_text()
	return true


func _result_number(value: int, color: String) -> String:
	var sign_prefix: String = "[color=%s]-[/color]" % SIGN_COLOR if value < 0 else ""
	return sign_prefix + "[color=%s]%d[/color]" % [color, absi(value)]


func _refresh_result_text() -> void:
	if last_values.is_empty():
		return

	var parts: PackedStringArray = []
	var total: int = 0
	var number_color: String = "#" + dice_color.to_html(false)
	for value: int in last_values:
		parts.append(_result_number(value, number_color))
		total += value
	if result_format == ResultFormat.OBJECT:
		values_label.text = "Fila %s · Col. %s" % [parts[0], parts[1]] if parts.size() == 2 else ""
		return
	if result_format == ResultFormat.RESULT:
		values_label.text = _result_number(total, TOTAL_COLOR)
		return
	var expression: String = ""
	for index: int in range(parts.size()):
		if index > 0:
			expression += "[color=%s] + [/color]" % SIGN_COLOR
			if last_values.size() > MAX_DICE and index % MAX_DICE == 0:
				expression += "\n"
		expression += parts[index]
	if last_values.size() > MAX_DICE:
		expression += "\n"
	var multiplier: int = _dice_multiplier
	if _critical_multiplier > 1 and CombatEncounter.is_critical(last_values):
		multiplier *= _critical_multiplier
	if multiplier > 1:
		var separator: String = "\n" if last_values.size() >= 3 else " "
		expression = "(%s)%s[color=%s]× %d[/color]" % [expression, separator, SIGN_COLOR, multiplier]
		total *= multiplier
	for bonus: int in _result_bonuses:
		var operator: String = " - " if bonus < 0 else " + "
		expression += "[color=%s]%s[/color]" % [SIGN_COLOR, operator]
		expression += _result_number(absi(bonus), BONUS_COLOR)
		total += bonus
	values_label.text = expression + "[color=%s] = [/color]" % SIGN_COLOR + _result_number(total, TOTAL_COLOR)


#region viewport

func _queue_resolution_update() -> void:
	if _resolution_update_queued:
		return
	_resolution_update_queued = true
	_apply_resolution_update.call_deferred()


func _apply_resolution_update() -> void:
	_resolution_update_queued = false
	if not is_inside_tree():
		return

	var screen_transform: Transform2D = get_viewport().get_screen_transform() * stage.get_global_transform_with_canvas()
	var pixel_scale: Vector2 = Vector2(screen_transform.x.length(), screen_transform.y.length())
	if pixel_scale.x <= 0.0 or pixel_scale.y <= 0.0 or stage.size.x <= 0.0 or stage.size.y <= 0.0:
		return
	var pixel_size: Vector2 = Vector2(maxf(2.0, roundf(stage.size.x * pixel_scale.x)), maxf(2.0, roundf(stage.size.y * pixel_scale.y)))
	var surface_scale: Vector2 = stage.size / pixel_size
	# Stretch drives the child viewport; the inverse scale preserves the UI footprint.
	if render_surface.size != pixel_size:
		render_surface.size = pixel_size
	if render_surface.scale != surface_scale:
		render_surface.scale = surface_scale
	_on_viewport_resized()


func _on_viewport_resized() -> void:
	# An idle tray renders once, but must repaint after its panel changes size.
	if not busy:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

#endregion

var qa_faces: Array[int] = []
var _qa_reroll_index: int = -1


func request_roll(count: int = 2, allow_extra_dice: bool = false) -> bool:
	# Stacked strength potions may exceed the normal four-die tray limit.
	if not is_node_ready() or busy or count < 1 or (count > MAX_DICE and not allow_extra_dice):
		return false
	_generation += 1
	_count = count
	_qa_reroll_index = -1
	used_recovery = false
	last_values.clear()
	values_label.text = ""
	_rebuild(count)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_set_state(State.ROLLING)
	limit_timer.start(maxf(0.01, roll_timeout))
	roller.prepare()
	roller.roll()
	roll_sound.play()
	roll_started.emit()
	return true


func request_reroll_lowest(values: Array[int]) -> bool:
	if not is_node_ready() or busy or values.is_empty() or values.size() != _count or roller.dices.size() != _count:
		return false
	for value: int in values:
		if value < 1 or value > 6:
			return false
	var selected: int = values.find(values.min())
	_qa_reroll_index = selected
	_generation += 1
	used_recovery = false
	last_values = values.duplicate()
	values_label.text = "Repitiendo el menor…"
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_set_state(State.ROLLING)
	limit_timer.start(maxf(0.01, roll_timeout))
	roller.reroll_one(values, selected)
	roll_sound.play()
	roll_started.emit()
	return true


func _rebuild(count: int) -> void:
	var had_extra: bool = values_label.fit_content
	if count > MAX_DICE and not had_extra:
		_normal_size = size
	roller.rolling = false
	roller.configure_for_count(count)
	values_label.fit_content = count > MAX_DICE
	stage.custom_minimum_size.y = 105.0 if count > MAX_DICE else 0.0
	if count <= MAX_DICE and had_extra:
		size = _normal_size
	var definitions: Array[DiceDef] = []
	for index: int in range(count):
		var definition: DiceDef = DiceDef.new()
		definition.name = "Dado%d" % (index + 1)
		definition.color = dice_color
		definitions.append(definition)
	roller.dice_set = definitions
	roller.park_dice()


func _on_settled(total: int) -> void:
	if state != State.ROLLING:
		return
		
	limit_timer.stop()
	var result: Dictionary = roller.per_dice_result()
	var values: Array[int] = []
	var sum: int = 0
	for definition: DiceDef in roller.dice_set:
		var value: int = int(result.get(definition.name, 0))
		if value < 1 or value > 6:
			_fail("No se pudo leer una cara del dado.")
			return
		values.append(value)
		sum += value
	if sum != total:
		_fail("La suma no coincide con las caras visibles.")
		return
	_apply_qa_faces(values)
	last_values = values
	_refresh_result_text()
	_set_state(State.GLOWING)
	dice_settled.emit(last_values.duplicate())
	_glow = create_tween()
	_glow.tween_property(flash, "color:a", 0.22, 0.08)
	_glow.tween_property(flash, "color:a", 0.0, GLOW_SECONDS - 0.08)
	_glow.finished.connect(_on_glow_finished.bind(_generation))


func _apply_qa_faces(values: Array[int]) -> void:
	if not Game.qa_tools_enabled() or qa_faces.is_empty():
		return
	for index: int in range(values.size()):
		if qa_faces.is_empty():
			break
		if _qa_reroll_index >= 0 and index != _qa_reroll_index:
			continue
		var face: int = qa_faces.pop_front()
		values[index] = face
		var die: Dice = roller.dices[index] as Dice
		die.transform = die.face_up_transform(face)
		die.reset_physics_interpolation()
		die.highlight()
		roller.result[roller.dice_set[index].name] = face


func _on_glow_finished(generation: int) -> void:
	if generation != _generation or state != State.GLOWING:
		return
	_glow = null
	_set_state(State.HOLDING)
	hold_timer.start(maxf(0.001, hold_seconds))


func _on_hold_finished() -> void:
	if state != State.HOLDING:
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_set_state(State.READY)
	result_ready.emit(last_values.duplicate())


func _on_roll_limit() -> void:
	if state != State.ROLLING:
		return
	if used_recovery:
		_fail("No se pudieron estabilizar los dados; puedes repetir la prueba.")
		return
	used_recovery = true
	limit_timer.start(RECOVERY_SECONDS)
	roller.recover_current_faces()


func cancel_roll() -> void:
	if not busy:
		return
	_generation += 1
	_stop_pending()
	_rebuild(_count)
	last_values.clear()
	values_label.text = ""
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_set_state(State.IDLE)
	roll_cancelled.emit()


func _stop_pending() -> void:
	roll_sound.stop()
	limit_timer.stop()
	hold_timer.stop()
	if _glow != null:
		_glow.kill()
		_glow = null
	flash.color.a = 0.0


func _fail(reason: String) -> void:
	_generation += 1
	_stop_pending()
	_rebuild(_count)
	values_label.text = ""
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_set_state(State.FAILED)
	roll_failed.emit(reason)


func _set_state(new_state: State) -> void:
	state = new_state
	state_changed.emit(state)
