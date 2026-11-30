extends RefCounted

const MUSIC := &"Music"
const EFFECTS := &"Effects"
const FIELDS := {"music": MUSIC, "sound": EFFECTS}


static func volume(options: ConfigFile, field: String) -> int:
	return clampi(int(options.get_value("play", field + "_volume", 100)), 1, 100)


static func apply(options: ConfigFile) -> void:
	for field: String in FIELDS:
		var bus := AudioServer.get_bus_index(FIELDS[field])
		AudioServer.set_bus_volume_db(bus, linear_to_db(volume(options, field) / 100.0))
