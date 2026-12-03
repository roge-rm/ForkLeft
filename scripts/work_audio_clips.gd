extends Resource

enum Sound { IDLE, POWER, PUMP, LOWER, ROLL, SCRUB, VENT, AIR, DOCK, WOOD, STEEL, CARTON, RACK, CHAIN, ELECTRIC,
	DIESEL_IDLE, DIESEL_POWER, CHIME, CAUTION, RAIN }

@export var clips: Dictionary[Vector3i, AudioStreamWAV] = {}



static func is_loop(sound: Sound) -> bool:
	return sound <= Sound.AIR or sound in [Sound.ELECTRIC, Sound.DIESEL_IDLE, Sound.DIESEL_POWER, Sound.RAIN]


func clip(sound: Sound, variant := 0, indoor := false) -> AudioStreamWAV:
	return clips[Vector3i(sound, variant, int(indoor))]
