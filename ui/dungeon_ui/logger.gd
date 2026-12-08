class_name Log
extends Node


enum Level { DEBUG, INFO, WARNING, ERROR, CRITICAL }


const BLUE = "#78baff"
const RED = "#ff8585"
const GREEN = "#8cdb91"
const GOLD = "#ffd479"
const MUTED = "#b6b6c8"
const ERROR_SOUND: AudioStream = preload("res://resources/sounds/error.mp3")

var error_sound: AudioStreamPlayer


func _ready() -> void:
	error_sound = AudioStreamPlayer.new()
	error_sound.bus = PlayerPreferences.EFFECTS
	error_sound.name = "ActionRejectedSound"
	error_sound.stream = ERROR_SOUND
	error_sound.volume_db = -10.0
	error_sound.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	error_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(error_sound)
	Game.events.log_added.connect(_on_log_added)


func _on_log_added(level: int, _message: String) -> void:
	if level == Level.WARNING:
		error_sound.play()


static func reject(message: String) -> void:
	# Explicit semantic rejection: never infer errors from message text or color.
	Game.events.log_added.emit(Level.WARNING, message)


static func info(message: String) -> void:
	Game.events.log_added.emit(Level.INFO, message)


static func paint(text: String, tint: String) -> String:
	# Escape names and other plain text before adding our own BBCode.
	return "[color=%s]%s[/color]" % [tint, text.replace("[", "[lb]")]


static func dice(values: Array[int], tint: String = BLUE) -> String:
	var faces: PackedStringArray = []
	for value: int in values:
		faces.append(str(value))
	return paint(" + ".join(faces), tint)
