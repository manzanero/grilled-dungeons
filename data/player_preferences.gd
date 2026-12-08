class_name PlayerPreferences
extends RefCounted

const MASTER = &"Master"
const MUSIC = &"Music"
const EFFECTS = &"Effects"
const BUSES = [MASTER, MUSIC, EFFECTS]
const MAX_VOLUME = 150.0
static var file_path: String = "user://player_preferences.cfg"
static var _config: ConfigFile = ConfigFile.new()


static func load_preferences() -> void:
	for name: StringName in [MUSIC, EFFECTS]:
		if AudioServer.get_bus_index(name) < 0:
			AudioServer.add_bus()
			var bus: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bus, name)
			AudioServer.set_bus_send(bus, MASTER)
	_config = ConfigFile.new()
	_config.load(file_path)
	for name: StringName in BUSES:
		var value: Variant = _config.get_value("volume", String(name), 100.0)
		var percent: float = float(value) if value is float or value is int else 100.0
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(name), clampf(percent, 0.0, MAX_VOLUME) / 100.0)


static func volume(name: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(name)) * 100.0


static func change_volume(name: StringName, percent: float) -> void:
	var value: float = clampf(percent, 0.0, MAX_VOLUME)
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(name), value / 100.0)
	_config.set_value("volume", String(name), value)
	_save()


static func guide_seen() -> bool:
	return _config.get_value("guide", "seen", false) == true


static func mark_guide_seen() -> void:
	if not guide_seen():
		_config.set_value("guide", "seen", true)
		_save()


static func _save() -> void:
	var error: Error = _config.save(file_path)
	if error != OK:
		push_warning("No se pudieron guardar las preferencias: %s" % error_string(error))
