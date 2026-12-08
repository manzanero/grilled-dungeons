class_name CombatImpact
extends Node3D

signal settled()
signal armor_block_contact()

const LUNGE_TIME = 0.095
const RECOVERY_TIME = 0.22
const FLASH_TIME = 0.075

var _player: Player
var _player_visual: MeshInstance3D
var _attacker: GeometryInstance3D
var _victim: GeometryInstance3D
var _attacker_rest: Vector3
var _victim_rest: Vector3
var _victim_material: Material
var _snapshot: Sprite3D
var _motion: Tween
var _spark_mesh: SphereMesh


func bind_player(player: Player) -> void:
	_player = player
	_player_visual = player.get_node("MeshInstance3D") as MeshInstance3D
	player.combat.melee_impact.connect(_on_melee_impact)
	player.combat.finished.connect(_on_encounter_finished)
	var gold: StandardMaterial3D = StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color(1.0, 0.81, 0.45)
	_spark_mesh = SphereMesh.new()
	_spark_mesh.radius = 0.055
	_spark_mesh.height = 0.11
	_spark_mesh.material = gold


func is_animating() -> bool:
	return _motion != null and _motion.is_valid()


func _on_melee_impact(player_attacks: bool, lethal: bool, blocked: bool) -> void:
	var cell: Cell = _player._encounter_cell
	if not is_instance_valid(cell) or cell.is_monster_walking:
		return
	var monster: Sprite3D = cell.dragon_placeholder if cell.is_exit else cell.monster_placeholder
	if not is_instance_valid(monster) or not monster.visible or monster.texture == null:
		return
	_reset_pose()
	_attacker = _player_visual
	_victim = monster
	if not player_attacks:
		_attacker = monster
		_victim = _player_visual
	if player_attacks and lethal:
		# Victory clears the actual encounter immediately. Keep its rendering only
		# until the impact lands; never defer loot, rewards, or room entry.
		_snapshot = monster.duplicate(0) as Sprite3D
		add_child(_snapshot)
		_snapshot.global_transform = monster.global_transform
		monster.hide()
		_victim = _snapshot
	_attacker_rest = _attacker.position
	_victim_rest = _victim.position
	_victim_material = _victim.material_override
	var heading: Vector3 = _victim.global_position - _attacker.global_position
	heading.y = 0.0
	if heading.is_zero_approx():
		heading = Vector3(_player.combat_direction.x, 0, _player.combat_direction.y) * (1.0 if player_attacks else -1.0)
	var direction: Vector3 = heading.normalized()
	var advance: float = minf(0.82, heading.length() * 0.42)
	var attacker_parent: Node3D = _attacker.get_parent_node_3d()
	var victim_parent: Node3D = _victim.get_parent_node_3d()
	var offset: Vector3 = attacker_parent.global_basis.inverse() * direction * advance
	var shake_axis: Vector3 = victim_parent.global_basis.inverse() * direction.cross(Vector3.UP)
	_motion = create_tween()
	_motion.tween_property(_attacker, "position", _attacker_rest + offset, LUNGE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_callback(_impact.bind(direction, blocked))
	_motion.tween_property(_attacker, "position", _attacker_rest, RECOVERY_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.parallel().tween_method(_shake.bind(shake_axis), 0.0, 1.0, RECOVERY_TIME)
	_motion.parallel().tween_callback(_restore_material).set_delay(FLASH_TIME)
	_motion.finished.connect(_finish)


func _impact(direction: Vector3, blocked: bool) -> void:
	if not is_instance_valid(_victim):
		return
	var flash: StandardMaterial3D = StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.albedo_color = Color.WHITE
	if _victim is Sprite3D:
		var sprite: Sprite3D = _victim as Sprite3D
		flash.albedo_texture = sprite.texture
		flash.billboard_mode = sprite.billboard
		flash.texture_filter = sprite.texture_filter
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		flash.alpha_scissor_threshold = 0.23
		flash.cull_mode = BaseMaterial3D.CULL_DISABLED
		flash.emission_enabled = true
		flash.emission = Color.WHITE
		flash.emission_energy_multiplier = 2.0
	_victim.material_override = flash
	_spawn_particles(_victim.global_position - direction * 0.22, -direction)
	if blocked:
		armor_block_contact.emit()


func _shake(progress: float, axis: Vector3) -> void:
	if is_instance_valid(_victim):
		_victim.position = _victim_rest + axis * sin(progress * TAU * 3.0) * (1.0 - progress) * 0.18


func _spawn_particles(origin: Vector3, direction: Vector3) -> void:
	var burst: CPUParticles3D = CPUParticles3D.new()
	burst.name = "ImpactBurst"
	burst.emitting = false
	burst.one_shot = true
	burst.amount = 10
	burst.explosiveness = 1.0
	burst.lifetime = 0.25
	burst.direction = direction + Vector3.UP * 0.4
	burst.spread = 85.0
	burst.initial_velocity_min = 1.8
	burst.initial_velocity_max = 4.0
	burst.scale_amount_min = 0.45
	burst.scale_amount_max = 1.0
	burst.gravity = Vector3(0, -6.0, 0)
	burst.mesh = _spark_mesh
	add_child(burst)
	burst.global_position = origin
	burst.finished.connect(burst.queue_free)
	burst.emitting = true


func _restore_material() -> void:
	if is_instance_valid(_victim):
		_victim.material_override = _victim_material


func _finish() -> void:
	_reset_pose()
	settled.emit()


func _reset_pose() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	if is_instance_valid(_attacker):
		_attacker.position = _attacker_rest
	if is_instance_valid(_victim):
		_victim.position = _victim_rest
		_restore_material()
	if is_instance_valid(_snapshot):
		_snapshot.hide()
		_snapshot.queue_free()
	_snapshot = null
	_attacker = null
	_victim = null
	_victim_material = null


func _on_encounter_finished(outcome: String) -> void:
	if outcome in ["escape", "vanished", "rescued"] and is_animating():
		_finish()
