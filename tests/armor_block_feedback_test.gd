class_name ArmorBlockFeedbackTest
extends Node

const WORLD = preload("res://assets/world/world.tscn")


func _fixture() -> World:
	Game.create_character("Prueba", 5, 1)
	Game.dungeon_id = 1
	Game.dungeon_variant = 1
	var world: World = WORLD.instantiate() as World
	add_child(world)
	world.player.set_process(false)
	return world


func _begin(world: World) -> Cell:
	var player: Player = world.player
	var cell: Cell = world.level.cells[player.grid_position + Vector2i.UP]
	cell.initialize(4, 0, true)
	cell.monster = MonsterCatalog.get_by_index(1)
	cell._update()
	player._encounter_cell = cell
	player.combat_direction = Vector2i.UP
	player.combat.begin(cell.monster)
	return cell


func test_armor_block_plays_only_block_sound_and_raises_label_at_contact() -> void:
	var world: World = _fixture()
	var player: Player = world.player
	var cell: Cell = _begin(world)
	var feedback: HealthFeedback = world.health_feedback
	Game.character.base_bonus = 0
	Game.character.base_armor = 4
	player.combat.dragon_scent_active = true
	var health: int = player.combat.health
	var rest: Vector3 = cell.monster_placeholder.position
	player.combat.resolve_round([1, 2], [3, 4])
	assert(player.combat.health == health and not feedback.blocked_label.visible)
	assert(not feedback.sounds[&"block"].playing and not feedback.sounds[&"damage"].playing)
	world.combat_impact._motion.custom_step(CombatImpact.LUNGE_TIME + 0.02)
	assert(cell.monster_placeholder.position != rest and feedback.blocked_label.visible)
	var block_stream: AudioStreamMP3 = feedback.sounds[&"block"].stream as AudioStreamMP3
	var source: AudioStreamMP3 = preload("res://resources/sounds/block.mp3")
	assert(block_stream.data == source.data and not block_stream.loop)
	assert(feedback.sounds[&"block"].playing and not feedback.sounds[&"damage"].playing)
	assert(feedback.active.size() == 1 and feedback.active[0].kind == &"block")
	var height: float = feedback.blocked_label.position.y
	feedback._process(0.7)
	assert(feedback.blocked_label.position.y < height and feedback.blocked_label.modulate.a < 1.0)
	feedback._process(HealthFeedback.DURATION)
	assert(not feedback.blocked_label.visible and feedback.active.is_empty())
	world.free()


func test_partial_armor_reduction_still_plays_damage_instead_of_block() -> void:
	var world: World = _fixture()
	var player: Player = world.player
	_begin(world)
	Game.character.base_bonus = 0
	Game.character.base_armor = 3
	player.combat.dragon_scent_active = true
	var health: int = player.combat.health
	player.combat.resolve_round([1, 2], [3, 4])
	world.combat_impact._motion.custom_step(CombatImpact.LUNGE_TIME + 0.02)
	assert(player.combat.health == health - 1 and world.health_feedback.sounds[&"damage"].playing)
	assert(not world.health_feedback.blocked_label.visible and not world.health_feedback.sounds[&"block"].playing)
	world.free()
