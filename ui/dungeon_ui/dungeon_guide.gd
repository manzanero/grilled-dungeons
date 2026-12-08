class_name DungeonGuide
extends DungeonDialog

signal closed()

const PAGES = [
	["Vence al dragón", "Tu objetivo principal es vencer al dragón de cada mazmorra y vivir para contarlo. Primero consigue el anillo: te permitirá resistir el combate contra el dragón. A veces la mazmorra te recompensa con un objeto inicial al entrar.", "world"],
	["Muévete por la mazmorra", "Usa WASD, las flechas o el control táctil izquierdo. Solo puedes moverte en las cuatro direcciones, no en diagonal.", "movement_joystick"],
	["Construye tu camino", "Ante una casilla sin explorar, camina hasta ella y los dados revelarán una sala. Gírala con Q/E o hacia los lados del joystick derecho. Avanzar fija la sala y te permite entrar o combatir; retroceder también la fija, pero vuelves sin coste, eso no es huir de un combate.", "rotation_joystick"],
	["Inventario y habilidad", "Pulsa un objeto para usarlo o equiparlo (depende del objeto). Mantén pulsado un objeto para leer su descripción. Lo mismo para en el retrato para consultar tu habilidad. Puedes equipar objetos entre asaltos, pero no mientras se resuelve una acción.", "inventory"],
	["Anillo mágico", "El anillo tiene su propio espacio en el inventario. Recogerlo aumenta 1d6 la vida máxima y permite enfrentar al dragón de la mazmorra actual.", "inventory"],
	["Retirada", "Si la mazmorra te sobrepasa, puedes retirarte a descansar y recuperar toda tu salud. Cada vez que vuelvas a entrar tras retirarte, la magia de la mazmorra te hará perder 1d6 objetos al azar (o todos los que tengas si son menos).", "retreat"],
	["Cómo se resuelve un asalto", "Pulsa hacia el monstruo para lanzar el siguiente asalto. Tus dados son azules y los suyos, rojos. Se comparan las sumas con sus bonos; si empatan, no hay daño. Si huyes, normalmente pierdes 1 de salud y el monstruo se cura.", "combat"],
	["Infligir daño", "Si tu total supera al del monstruo, le infliges la diferencia. El número flotante indica la salud que ha perdido.", "combat"],
	["Recibir daño", "Si el total del monstruo supera al tuyo, la diferencia es el daño antes de descontar tu protección.", "combat"],
	["Bloquear un golpe", "La armadura reduce el daño. Si cubre toda la diferencia, verás «Bloqueado» y no perderás salud.", "combat"],
	["Golpe crítico", "Si al menos dos de tus dados muestran el mismo número, se duplica la suma de tus dados, no el bono de combate.", "combat"],
	["Ataque a distancia", "Antes de entrar en combate, selecciona la casilla del monstruo y pulsa el arma o hechizo a distancia. El blanco debe estar en línea recta, dentro del alcance y sin obstáculos. Puedes disparar antes de fijar una casilla para terminar la construcción y empezar el comate directamente", "world"],
	["¡A explorar!", "Pulsa Esc o el botón de menú para abrir Pausa. Allí puedes pulsar «Ayuda» para volver a ver esta guía.", "menu"],
]
const FIRST_SCREENSHOT_PAGE = 7

@export var inflict_image: Texture2D
@export var damage_image: Texture2D
@export var block_image: Texture2D
@export var critical_image: Texture2D
@export var ranged_image: Texture2D

class Spotlight extends Control:
	var hole: Rect2

	func _draw() -> void:
		var outer: Rect2 = Rect2(Vector2.ZERO, size)
		var dim: Color = Color(0, 0, 0, 0.73)
		if not hole.has_area():
			draw_rect(outer, dim)
			return
		draw_rect(Rect2(0, 0, size.x, hole.position.y), dim)
		draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), dim)
		draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), dim)
		draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), dim)
		draw_rect(hole, Color(0.95, 0.83, 0.56), false, 3.0)

var page: int = 0
var _targets: Dictionary[String, Control] = {}
var _back: Button
var _count: Label
var _example: PanelContainer
var _image: TextureRect
var _placeholder: Label
var _spotlight: Spotlight
@onready var _shade: ColorRect = $Layer/Shade
@onready var _center: CenterContainer = $Layer/Shade/Center
@onready var _frame: PanelContainer = $Layer/Shade/Center/Frame


func _ready() -> void:
	super._ready()
	_shade.color = Color.TRANSPARENT
	_spotlight = Spotlight.new()
	_spotlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.add_child(_spotlight)
	_shade.move_child(_spotlight, 0)
	_spotlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spotlight.resized.connect(_spotlight.queue_redraw)
	var extra: VBoxContainer = _content.get_node("Extra") as VBoxContainer
	_example = PanelContainer.new()
	_example.custom_minimum_size.y = 144.0
	extra.add_child(_example)
	_image = TextureRect.new()
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_example.add_child(_image)
	_placeholder = Label.new()
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_example.add_child(_placeholder)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	extra.add_child(_count)
	extra.show()
	_back = Button.new()
	_back.text = "Atrás"
	_back.custom_minimum_size = Vector2(90, 40)
	var buttons: HBoxContainer = get_ok_button().get_parent() as HBoxContainer
	buttons.add_child(_back)
	buttons.move_child(_back, 0)
	buttons.move_child(get_ok_button(), 1)
	_back.pressed.connect(_previous)
	confirmed.connect(_next)
	canceled.connect(_close)


func start(targets: Dictionary[String, Control]) -> void:
	_targets = targets
	page = 0
	_show_page()


func _show_page() -> void:
	var entry: Array = PAGES[page]
	title = entry[0]
	dialog_text = entry[1]
	ok_button_text = "Siguiente"
	cancel_button_text = "Cerrar"
	_back.disabled = page == 0
	get_ok_button().disabled = page == PAGES.size() - 1
	_count.text = "%d/%d" % [page + 1, PAGES.size()]
	var examples: Array[Texture2D] = [inflict_image, damage_image, block_image, critical_image, ranged_image]
	var image_index: int = page - FIRST_SCREENSHOT_PAGE
	_example.visible = image_index >= 0 and image_index < examples.size()
	if _example.visible:
		_image.texture = examples[image_index]
		_placeholder.visible = _image.texture == null
		_placeholder.text = "Captura: %s" % title
	open()
	open_modal([_back, get_ok_button(), get_cancel_button()], get_cancel_button() if get_ok_button().disabled else get_ok_button())
	_layout_spotlight.call_deferred()


func _process(_delta: float) -> void:
	if visible:
		_layout_spotlight()


func _layout_spotlight() -> void:
	if not visible:
		return
	var bounds: Rect2 = Rect2(Vector2.ZERO, _shade.size)
	var target: Control = _targets.get(PAGES[page][2])
	var hole: Rect2 = Rect2()
	if is_instance_valid(target) and target.is_visible_in_tree():
		var to_shade: Transform2D = _shade.get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas()
		hole = (to_shade * Rect2(Vector2.ZERO, target.size)).grow(4.0).intersection(bounds)
	if hole != _spotlight.hole:
		_spotlight.hole = hole
		_spotlight.queue_redraw()
	var area: Rect2 = bounds.grow(-12.0)
	if hole.has_area():
		var half: Vector2 = _frame.get_combined_minimum_size()
		var choices: Array[Rect2] = [
			Rect2(area.position, Vector2(hole.position.x - 20.0, area.size.y)),
			Rect2(hole.end.x + 8.0, area.position.y, area.end.x - hole.end.x - 8.0, area.size.y),
			Rect2(area.position, Vector2(area.size.x, hole.position.y - 20.0)),
			Rect2(area.position.x, hole.end.y + 8.0, area.size.x, area.end.y - hole.end.y - 8.0),
		]
		var best_area: float = 0.0
		for choice: Rect2 in choices:
			if choice.size.x >= half.x and choice.size.y >= half.y and choice.get_area() > best_area:
				area = choice
				best_area = choice.get_area()
		if best_area == 0.0:
			var top: float = maxf(area.position.y, area.end.y - half.y - 12.0)
			area.size.y -= top - area.position.y
			area.position.y = top
	_center.offset_left = area.position.x
	_center.offset_top = area.position.y
	_center.offset_right = area.end.x - bounds.size.x
	_center.offset_bottom = area.end.y - bounds.size.y


func _next() -> void:
	if visible and page + 1 < PAGES.size():
		page += 1
		_show_page()


func _previous() -> void:
	if visible and page > 0:
		page -= 1
		_show_page()


func _close() -> void:
	if visible:
		hide()
		closed.emit()
