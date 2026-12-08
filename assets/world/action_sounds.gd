class_name ActionSounds
extends Node
## Semantic action effects and a loop shared by actors while walking.

signal played(kind: StringName)

const STREAMS = {
	&"object_move": preload("res://resources/sounds/unequip.mp3"),
	&"magic": preload("res://resources/sounds/magic.mp3"),
	&"potion": preload("res://resources/sounds/potion.mp3"),
	&"ring": preload("res://resources/sounds/ring.mp3"),
	&"fall": preload("res://resources/sounds/fall.mp3"),
	&"rocks": preload("res://resources/sounds/rocks.mp3"),
}

const STEPS: AudioStreamMP3 = preload("res://resources/sounds/steps.mp3")

var sounds: Dictionary[StringName, AudioStreamPlayer] = {}
var footsteps: AudioStreamPlayer
var _walking_actors: Dictionary[int, bool] = {}


func bind_world(owner_world: World) -> void:
	for kind: StringName in STREAMS:
		var sound: AudioStreamPlayer = AudioStreamPlayer.new()
		sound.name = String(kind).capitalize().replace(" ", "") + "Sound"
		sound.stream = STREAMS[kind] as AudioStream
		sound.bus = PlayerPreferences.EFFECTS
		sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		sound.max_polyphony = 4
		if kind == &"fall":
			# Falling immediately pauses the dungeon for the forced-retreat dice.
			sound.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(sound)
		sounds[kind] = sound
	Game.events.action_sound_requested.connect(play)
	owner_world.player.ring_collected.connect(_on_ring_collected)

	var loop: AudioStreamMP3 = STEPS.duplicate() as AudioStreamMP3
	loop.loop = true
	footsteps = AudioStreamPlayer.new()
	footsteps.name = "Footsteps"
	footsteps.stream = loop
	footsteps.bus = PlayerPreferences.EFFECTS
	footsteps.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	footsteps.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(footsteps)
	var player: Player = owner_world.player
	player.movement_state_changed.connect(_on_player_walk_changed.bind(player))
	player.combat.changed.connect(_on_player_walk_changed.bind(player))
	for cell: Cell in owner_world.level.cells.values():
		cell.monster_walk_state_changed.connect(_set_walking.bind(cell.get_instance_id()))


func _on_player_walk_changed(player: Player) -> void:
	_set_walking(player.is_walking(), player.get_instance_id())


func _set_walking(walking: bool, actor_id: int) -> void:
	# Traversal can emit its final stop after this audio player leaves the tree.
	if not is_instance_valid(footsteps) or not footsteps.is_inside_tree():
		return
	if walking:
		_walking_actors[actor_id] = true
	else:
		_walking_actors.erase(actor_id)
	if _walking_actors.is_empty():
		footsteps.stop()
	elif not footsteps.playing:
		footsteps.play()


func _on_ring_collected(_cell: Cell) -> void:
	play(&"ring")


func play(kind: StringName) -> void:
	if not sounds.has(kind) or get_tree().paused:
		return
	sounds[kind].play()
	played.emit(kind)
