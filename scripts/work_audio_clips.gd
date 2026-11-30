extends Resource

enum Sound { IDLE, POWER, PUMP, LOWER, ROLL, SCRUB, VENT, AIR, DOCK, WOOD, STEEL, CARTON, RACK, CHAIN }

@export var clips: Dictionary[Vector3i, AudioStreamWAV] = {}


func clip(sound: Sound, variant := 0, indoor := false) -> AudioStreamWAV:
	return clips[Vector3i(sound, variant, int(indoor))]
