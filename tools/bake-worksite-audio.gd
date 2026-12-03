extends SceneTree

# Run with Godot --headless --path . -s tools/bake-worksite-audio.gd.
const Bank := preload("res://scripts/work_audio_clips.gd")
const Sound := Bank.Sound
const RATE := 22050
const DURATIONS: Array[float] = [4.0, 5.0, 3.0, 4.0, 5.0, 3.0, 8.0, 7.0, 1.2, 0.58, 0.55, 0.43, 0.78, 0.36, 5.0, 5.0, 6.0, 0.80, 0.46, 8.0]


func _initialize() -> void:
	var bank := Bank.new()
	for sound: Sound in Sound.values():
		if Bank.is_loop(sound):
			bank.clips[Vector3i(sound, 0, 0)] = _render(sound, 0, false)
			continue
		for variant: int in 3:
			bank.clips[Vector3i(sound, variant, 0)] = _render(sound, variant, false)
			bank.clips[Vector3i(sound, variant, 1)] = _render(sound, variant, true)
	var result := ResourceSaver.save(bank, "res://audio/worksite.res")
	if result != OK:
		printerr("Could not save worksite audio: ", error_string(result))
	quit(0 if result == OK else 1)


static func _render(sound: Sound, variant: int, indoor: bool) -> AudioStreamWAV:
	if sound == Sound.RAIN:
		return _render_rain()
	var length := DURATIONS[sound]
	var frames := roundi(RATE * length)
	var loop := Bank.is_loop(sound)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217 + sound * 133 + variant * 31
	var low := 0.0
	var mid := 0.0
	var tone := 1.0 + variant * 0.077
	for index: int in frames:
		var t := float(index) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.012)
		mid = lerpf(mid, noise, 0.15)
		var edge := smoothstep(0.0, 0.06, minf(t, length - t))
		var sample := 0.0
		match sound:
			Sound.IDLE, Sound.POWER:
				var phase := TAU * (34.0 if sound == Sound.IDLE else 58.0) * t
				phase += 0.35 * sin(TAU * t / length)
				var pulse := pow(0.5 + 0.5 * cos(phase), 5.0)
				sample = (pulse - 0.246) * (0.51 if sound == Sound.IDLE else 0.69)
				sample += sin(phase * 2.0 - 0.4) * 0.17 + sin(phase * 3.0) * 0.09
				sample += mid * edge * (0.2 + pulse * 0.48)
			Sound.DIESEL_IDLE, Sound.DIESEL_POWER:
				var loaded := sound == Sound.DIESEL_POWER
				var phase := TAU * (51.0 if loaded else 28.0) * t + 0.24 * sin(TAU * t / length)
				var knock := pow(0.5 + 0.5 * cos(phase), 12.0)
				var uneven := 0.87 + 0.13 * cos(phase * 0.5)
				sample = (knock - 0.16) * uneven * 0.54 + 0.22 * sin(phase - 0.72)
				sample += 0.095 * sin(phase * 4.0 - 0.25) + mid * edge * (0.27 + knock * 0.55)
			Sound.ELECTRIC:
				var phase := TAU * 154.0 * t + 0.19 * sin(TAU * t / length)
				sample = 0.42 * sin(phase) + 0.17 * sin(phase * 2.0) + 0.07 * sin(phase * 4.0)
				sample *= 0.92 + 0.08 * sin(TAU * 9.4 * t)
				sample += mid * edge * 0.14
			Sound.PUMP:
				var phase := TAU * 144.0 * t
				sample = (0.35 * sin(phase) + 0.18 * sin(phase * 3.0) + 0.11 * sin(phase * 5.0))
				sample *= 0.85 + 0.15 * sin(TAU * 11.0 * t)
				sample += mid * edge * 0.26
			Sound.LOWER:
				sample = (mid - low) * edge * (0.74 + sin(TAU * 19.0 * t) * 0.18)
				sample += sin(TAU * 86.0 * t) * 0.10
			Sound.ROLL:
				sample = (low * 1.05 + mid * 0.34) * edge * (0.79 + sin(TAU * 5.0 * t) * 0.21)
			Sound.SCRUB:
				sample = (mid * 0.74 - low * 0.47) * edge * (0.77 + 0.23 * sin(TAU * 28.0 * t))
			Sound.VENT:
				sample = 0.18 * sin(TAU * 59.0 * t) + 0.055 * sin(TAU * 118.0 * t)
				sample += (low * 1.2 + mid * 0.38) * edge * (0.8 + 0.2 * cos(TAU * t / length))
			Sound.AIR:
				sample = (low * 1.9 + mid * 0.46) * edge
				sample *= 0.72 + 0.20 * sin(TAU * t / length) + 0.08 * sin(TAU * 3.0 * t / length)
			Sound.DOCK:
				var rattle := 0.60 + 0.40 * cos(TAU * 15.0 * t)
				sample = (mid * 0.54 + 0.17 * sin(TAU * 206.0 * t)) * edge * rattle * exp(-5.3 * t)
			Sound.WOOD:
				sample = (0.49 * sin(TAU * 123.0 * tone * t) + 0.22 * sin(TAU * 227.0 * tone * t)
					+ mid * 0.81) * _hit(t, 26.0)
			Sound.STEEL:
				sample = (0.22 * sin(TAU * 736.0 * tone * t) + 0.17 * sin(TAU * 1223.0 * tone * t)
					+ 0.09 * sin(TAU * 1831.0 * tone * t)) * _hit(t, 12.0)
				sample += mid * 0.82 * _hit(t, 85.0)
			Sound.CARTON:
				sample = (0.74 * mid + 0.26 * noise) * (_hit(t, 35.0) + 0.62 * _hit(t - 0.039 / tone, 38.0))
				sample += sin(TAU * 78.0 * tone * t) * 0.23 * _hit(t, 34.0)
			Sound.RACK:
				for strike: float in [0.0, 0.054, 0.107, 0.188]:
					var strike_time := t - strike / tone
					sample += (0.27 * sin(TAU * 127.0 * tone * strike_time)
						+ 0.13 * sin(TAU * 675.0 * tone * strike_time) + 0.60 * mid) * _hit(strike_time, 22.0)
			Sound.CHAIN:
				var chatter := _hit(t, 75.0) + 0.54 * _hit(t - 0.030 / tone, 53.0)
				sample = (0.31 * sin(TAU * 1181.0 * tone * t) + mid * 0.38) * chatter
			Sound.CHIME:
				# G5 then C6, a rising fourth.
				sample = 0.30 * _bell(t, 783.99, 6.5) + 0.30 * _bell(t - 0.105, 1046.5, 5.5)
			Sound.CAUTION:
				# D5 down to A4 with a slow attack, quieter than the chime.
				sample = 0.20 * _soft(t, 587.33, 11.0) + 0.20 * _soft(t - 0.15, 440.0, 9.0)
		if not loop:
			sample *= smoothstep(0.0, 0.035, length - t)
			if indoor:
				# Two short reflections from the walls. The direct hit keeps its attack.
				for tap: Vector2i in [Vector2i(638, 5), Vector2i(1125, 3)]:
					if index >= tap.x:
						sample += data.decode_s16((index - tap.x) * 2) * (float(tap.y) / 327670.0)
				sample *= smoothstep(0.0, 0.012, length - t)
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))

	if loop:
		# Godot 4.7.2 may mix the frame at loop_end before wrapping.
		data.append_array(data.slice(0, 2))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	return stream


## Steady rain: a soft hiss with fine patter and the odd heavier drip off the guard. Rendered
## long and crossfaded end into start, so the loop has no seam and no dip.
static func _render_rain() -> AudioStreamWAV:
	var frames := roundi(RATE * DURATIONS[Sound.RAIN])
	var overlap := roundi(RATE * 0.5)
	var total := frames + overlap
	var rng := RandomNumberGenerator.new()
	rng.seed = 90417
	var samples := PackedFloat32Array()
	samples.resize(total)
	var low := 0.0
	var mid := 0.0
	var high := 0.0
	for index: int in total:
		var t := float(index) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.02)
		mid = lerpf(mid, noise, 0.22)
		high = lerpf(high, noise - mid, 0.6)
		var swell := 0.86 + 0.09 * sin(TAU * t / 4.0) + 0.05 * sin(TAU * t / 1.6 + 1.3)
		samples[index] = ((mid - low) * 0.34 + high * 0.30 + low * 0.10) * swell
	# Patter: many tiny ticks of filtered noise, and a few drips with a short ring.
	for drop: int in roundi(total / float(RATE) * 70.0):
		var start := rng.randi_range(0, total - 1)
		var size := rng.randf_range(0.03, 0.12)
		var decay := rng.randf_range(260.0, 520.0)
		var smooth := 0.0
		for step: int in mini(roundi(RATE * 0.03), total - start):
			smooth = lerpf(smooth, rng.randf_range(-1.0, 1.0), 0.5)
			samples[start + step] += smooth * size * exp(-decay * step / RATE)
	for drip: int in roundi(total / float(RATE) * 2.5):
		var start := rng.randi_range(0, total - 1)
		var pitch := rng.randf_range(1300.0, 2600.0)
		var size := rng.randf_range(0.04, 0.09)
		for step: int in mini(roundi(RATE * 0.08), total - start):
			var at := float(step) / RATE
			samples[start + step] += sin(TAU * pitch * at * (1.0 + at * 3.0)) * size * minf(1.0, at * 3000.0) * exp(-55.0 * at)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for index: int in frames:
		var sample := samples[index]
		if index < overlap:
			# Equal-power crossfade from the rendered tail into the start.
			var blend := float(index) / overlap
			sample = samples[index] * sin(blend * PI * 0.5) + samples[frames + index] * cos(blend * PI * 0.5)
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	# Godot 4.7.2 may mix the frame at loop_end before wrapping.
	data.append_array(data.slice(0, 2))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	return stream


static func _bell(t: float, frequency: float, decay: float) -> float:
	if t < 0.0:
		return 0.0
	var envelope := minf(1.0, t * 250.0) * exp(-decay * t)
	return envelope * (sin(TAU * frequency * t) + 0.22 * sin(TAU * 2.0 * frequency * t) * exp(-9.0 * t)
		+ 0.06 * sin(TAU * 3.0 * frequency * t) * exp(-14.0 * t))


static func _soft(t: float, frequency: float, decay: float) -> float:
	if t < 0.0:
		return 0.0
	var envelope := minf(1.0, t * 70.0) * exp(-decay * t)
	return envelope * (sin(TAU * frequency * t) + 0.12 * sin(TAU * 3.0 * frequency * t))


static func _hit(t: float, decay: float) -> float:
	return minf(1.0, maxf(0.0, t) * 1400.0) * exp(-decay * maxf(0.0, t))
