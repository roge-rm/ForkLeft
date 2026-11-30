extends Resource

enum Sound { IDLE, POWER, PUMP, LOWER, ROLL, SCRUB, VENT, AIR, DOCK, WOOD, STEEL, CARTON, RACK, CHAIN, ELECTRIC }

@export var clips: Dictionary[Vector3i, AudioStreamWAV] = {}



static func is_loop(sound: Sound) -> bool:
	return sound <= Sound.AIR or sound == Sound.ELECTRIC


func clip(sound: Sound, variant := 0, indoor := false) -> AudioStreamWAV:
	return clips[Vector3i(sound, variant, int(indoor))]
