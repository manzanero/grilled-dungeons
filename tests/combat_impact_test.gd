class_name CombatImpactTest
extends Node

var _helper: RangedAttackTest


func _fixture() -> DungeonUi:
	_helper = RangedAttackTest.new()
	add_child(_helper)
	return _helper._fixture()


func _begin(ui: DungeonUi, dragon: bool = false) -> Cell:
	var player: Player = ui.world.player
	var cell: Cell = _helper._monster(ui, player.grid_position + Vector2i.UP)
	if dragon:
		cell.monster = null
		cell.is_exit = true
		Game.character.has_ring = true
	cell._update()
	assert(player.move_to_adjacent(Vector2i.UP))
	player._process(100.0)
	assert(player.combat.active)
	return cell


func _dispose(ui: DungeonUi) -> void:
	await _helper._dispose(ui)
	_helper.free()


func test_either_side_lunges_and_victim_flashes_shakes_and_emits_particles() -> void:
	for player_attacks: bool in [true, false]:
		var ui: DungeonUi = _fixture()
		var player: Player = ui.world.player
		var cell: Cell = _begin(ui, not player_attacks)
		var monster: Sprite3D = cell.monster_placeholder if player_attacks else cell.dragon_placeholder
		var body: MeshInstance3D = player.get_node("MeshInstance3D") as MeshInstance3D
		var striker: GeometryInstance3D = body if player_attacks else monster
		var victim: GeometryInstance3D = monster if player_attacks else body
		var start: Vector3 = striker.global_position
		var victim_rest: Vector3 = victim.position
		var player_position: Vector3 = player.global_position
		var original_material: Material = victim.material_override
		Game.character.base_bonus = 0
		var blue: Array[int] = []
		var red: Array[int] = []
		blue.assign([4, 5] if player_attacks else [1, 2])
		red.assign([1, 2] if player_attacks else [5, 6])
		player.combat.resolve_round(blue, red)
		var impact: CombatImpact = ui.world.combat_impact
		assert(impact.is_animating())
		impact._motion.custom_step(CombatImpact.LUNGE_TIME + 0.02)
		assert((striker.global_position - start).dot(victim.global_position - start) > 0.0)
		assert(victim.position != victim_rest and victim.material_override != original_material)
		assert(impact.get_node_or_null("ImpactBurst") is CPUParticles3D)
		impact._motion.custom_step(1.0)
		assert(striker.global_position.is_equal_approx(start) and victim.position.is_equal_approx(victim_rest))
		assert(player.global_position == player_position and victim.material_override == original_material)
		await _dispose(ui)


func test_spell_prevention_ties_and_other_damage_do_not_create_impact() -> void:
	var ui: DungeonUi = _fixture()
	var player: Player = ui.world.player
	_begin(ui)
	Game.character.base_bonus = 0
	player.combat.resolve_round([1, 2], [5, 6], true)
	assert(not ui.world.combat_impact.is_animating())
	player.combat.dragon_scent_active = true # Zero enemy bonus for an exact tie.
	player.combat.resolve_round([5, 6], [5, 6])
	assert(player.combat.last_round.player_total == player.combat.last_round.monster_total)
	assert(not ui.world.combat_impact.is_animating())
	player.combat.health -= 1
	assert(not ui.world.combat_impact.is_animating())
	await _dispose(ui)


func test_victory_keeps_visual_until_impact_without_delaying_logical_resolution() -> void:
	var ui: DungeonUi = _fixture()
	var cell: Cell = _begin(ui)
	var player: Player = ui.world.player
	player.combat.enemy_health = 1
	player.combat.resolve_round([6, 6], [1, 2])
	var impact: CombatImpact = ui.world.combat_impact
	assert(not player.combat.active and cell.get_encounter() == null)
	assert(impact._snapshot != null and impact._snapshot.visible and not cell.monster_placeholder.visible)
	impact._motion.custom_step(CombatImpact.LUNGE_TIME + 0.02)
	assert(impact._snapshot.material_override != null)
	impact._motion.custom_step(1.0)
	assert(impact._snapshot == null)
	await _dispose(ui)


func test_lethal_monster_impact_finishes_before_the_defeat_modal_pauses_the_world() -> void:
	var ui: DungeonUi = _fixture()
	_begin(ui)
	var player: Player = ui.world.player
	Game.character.base_bonus = 0
	player.combat.health = 1
	player.combat.resolve_round([1, 2], [6, 6])
	assert(player.is_dead and not ui.level_actions.defeat.visible and not get_tree().paused)
	ui.world.combat_impact._motion.custom_step(1.0)
	await get_tree().process_frame
	assert(ui.level_actions.defeat.visible and get_tree().paused)
	await _dispose(ui)
