class_name MusicDirector
extends Node

# Autoload: Music. Playback survives scene changes.
enum Track { NONE = -1, MENU, DUNGEON, COMBAT, DEFEAT }

const FADE_SECONDS = 0.6
const MUSIC_VOLUME_DB = -16.0
# Explicit dependencies also include these tracks in exported builds.
const SOURCES = {
	Track.MENU: preload("res://resources/lfs/music_loops/Short Casual Game Music Loops/Short Casual Loop #1.wav"),
	Track.DUNGEON: preload("res://resources/lfs/music_loops/Mystical & Space Ambient/Space Ambient #1.wav"),
	Track.COMBAT: preload("res://resources/lfs/music_loops/Short Casual Game Music Loops/Short Space Casual Loop #3.wav"),
	Track.DEFEAT: preload("res://resources/lfs/music_loops/Orchestral Music Themes/Lyric &  Fantasy Orchestral Themes/Lyric & Fantasy Theme #1.wav"),
}
const PLAYER_NAMES = {Track.MENU: "Menu", Track.DUNGEON: "Dungeon", Track.COMBAT: "Combat", Track.DEFEAT: "Defeat"}

var current_track: Track = Track.NONE
var _players: Dictionary = {}
var _fade: Tween


func _ready() -> void:
	# Modal gameplay pauses must not suspend music or its crossfade.
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlayerPreferences.load_preferences()
	for track: int in SOURCES:
		# Do not mutate the imported/shared resource or its import settings.
		var stream: AudioStreamWAV = SOURCES[track].duplicate() as AudioStreamWAV
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = PLAYER_NAMES[track]
		player.stream = stream
		player.bus = PlayerPreferences.MUSIC
		player.volume_linear = 0.0
		add_child(player)
		_players[track] = player


func play_menu() -> void:
	_play(Track.MENU)


func play_dungeon() -> void:
	_play(Track.DUNGEON)


func play_combat() -> void:
	_play(Track.COMBAT)


func play_defeat() -> void:
	_play(Track.DEFEAT)


func _play(track: Track) -> void:
	var incoming: AudioStreamPlayer = _players[track] as AudioStreamPlayer
	# In particular, menu -> level selector must not restart the same music.
	if current_track == track and incoming.playing:
		return
	if _fade != null:
		_fade.kill()
	current_track = track
	if not incoming.playing:
		incoming.volume_linear = 0.0
		incoming.play()
	# Keep an interrupted fade's current gain/playhead, even on rapid switches.
	_fade = create_tween().set_parallel(true)
	for key: int in _players:
		var player: AudioStreamPlayer = _players[key] as AudioStreamPlayer
		var gain: float = db_to_linear(MUSIC_VOLUME_DB) if key == track else 0.0
		_fade.tween_property(player, "volume_linear", gain, FADE_SECONDS)
	_fade.finished.connect(_stop_inactive)


func _stop_inactive() -> void:
	for track: int in _players:
		if track != current_track:
			var player: AudioStreamPlayer = _players[track] as AudioStreamPlayer
			player.stop()
	_fade = null
