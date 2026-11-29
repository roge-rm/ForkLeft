extends Node

const MIX_RATE := 16000
const MAST_LOOP := 0
const TIRE_LOOP := 1
const LOAD_HIT := 2

static var _clips: Array[AudioStreamWAV] = []

@onready var _controls = get_parent()
@onready var _truck = get_node("../../Truck")
@onready var _mast = _truck.get_node("MastMount")
@onready var _pallet: RigidBody3D = get_node("../../PracticePallet")

var _motor: AudioStreamPlayer
var _tires: AudioStreamPlayer
var _load_hit: AudioStreamPlayer
var _motor_level := 0.0
var _tire_level := 0.0
var _last_height := 0.0
var _last_tilt := 0.0
var _last_pallet_velocity := Vector3.ZERO
var _last_tine_contact := false
var _warning_time := 0.0
var _impact_delay := 0.0


func _ready() -> void:
	name = "TruckFeedback"
	_last_height = _mast.height
	_last_tilt = _mast.tilt
	if _clips.is_empty():
		_clips = [_make_clip(MAST_LOOP), _make_clip(TIRE_LOOP), _make_clip(LOAD_HIT)]
	_motor = _new_player(_clips[MAST_LOOP])
	_tires = _new_player(_clips[TIRE_LOOP])
	_load_hit = _new_player(_clips[LOAD_HIT])
	_pallet.contact_monitor = true
	_pallet.body_entered.connect(_on_load_contact)


func _physics_process(delta: float) -> void:
	var mast_travel := absf(_mast.height - _last_height)
	var tilt_travel := absf(_mast.tilt - _last_tilt)
	var lifting := (absf(_controls.lift) > 0.01 and mast_travel > 0.0001
		and mast_travel < 0.05)
	var tilting := (absf(_controls.tilt) > 0.01 and tilt_travel > 0.0001
		and tilt_travel < 0.05)
	var enabled: bool = _controls.driving_enabled and not _truck.freeze
	_last_height = _mast.height
	_last_tilt = _mast.tilt
	_update_warning(delta, enabled)

	var sound: bool = enabled and _controls.sound_enabled
	var speed := Vector2(_truck.linear_velocity.x, _truck.linear_velocity.z).length()
	var scrub := clampf(_truck.tire_scrub / 2.5, 0.0, 1.0)
	var tire_target := minf(maxf(0.0, speed - 0.15) * 0.027 + scrub * 0.075, 0.20)
	var motor_target := 0.19 if lifting else 0.12
	_motor_level = move_toward(_motor_level, motor_target if sound and (lifting or tilting) else 0.0, delta * 3.4)
	_tire_level = move_toward(_tire_level, tire_target if sound and _truck.grounded else 0.0, delta * 2.4)
	_set_loop(_motor, _motor_level, 1.0 if _controls.lift >= 0.0 else 0.83)
	_set_loop(_tires, _tire_level, 0.70 + minf(speed, 6.0) * 0.12)

	_impact_delay = maxf(0.0, _impact_delay - delta)
	if not _controls.sound_enabled:
		_load_hit.stop()
	var tine_contact: bool = _pallet.get("tine_contact")
	if sound and tine_contact and not _last_tine_contact and (lifting or tilting):
		_play_hit(0.24)
	_last_tine_contact = tine_contact
	_last_pallet_velocity = _pallet.linear_velocity


func _update_warning(delta: float, enabled: bool) -> void:
	if not enabled:
		_warning_time = 0.0
		_controls.stability_warning = false
		return
	var weak_support: bool = _truck.grounded and _truck.support_margin < 0.22
	var leaning: bool = _truck.global_basis.y.y < 0.965
	_warning_time = clampf(_warning_time + delta * (1.0 if weak_support or leaning else -0.45), 0.0, 0.20)
	_controls.stability_warning = _warning_time >= (0.05 if _controls.stability_warning else 0.10)


func _on_load_contact(_body: Node) -> void:
	if not _controls.driving_enabled or not _controls.sound_enabled:
		return
	var impact := _last_pallet_velocity.length()
	if impact >= 0.16:
		_play_hit(clampf(impact * 0.65, 0.16, 1.0))


func _play_hit(strength: float) -> void:
	if _impact_delay > 0.0:
		return
	_impact_delay = 0.16
	_load_hit.volume_db = linear_to_db(strength * 0.50)
	_load_hit.play()


func _new_player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	return player


func _set_loop(player: AudioStreamPlayer, level: float, pitch: float) -> void:
	if level <= 0.001:
		if player.playing:
			player.stop()
		return
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(level)
	if not player.playing:
		player.play()


static func _make_clip(kind: int) -> AudioStreamWAV:
	var frames := MIX_RATE / 2 if kind != LOAD_HIT else MIX_RATE / 5
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 211 + kind
	var filtered_noise := 0.0
	for i: int in frames:
		var t := float(i) / MIX_RATE
		filtered_noise = lerpf(filtered_noise, rng.randf_range(-1.0, 1.0), 0.22)
		var sample := 0.0
		match kind:
			MAST_LOOP:
				sample = (0.47 * sin(TAU * 138.0 * t) + 0.22 * sin(TAU * 276.0 * t)
					+ 0.10 * sin(TAU * 414.0 * t)) * (0.86 + 0.12 * cos(TAU * 18.0 * t))
			TIRE_LOOP:
				var seam := clampf(minf(t, 0.50 - t) * 160.0, 0.0, 1.0)
				sample = filtered_noise * seam * 0.94 + sin(TAU * 64.0 * t) * 0.12
			LOAD_HIT:
				var envelope := minf(1.0, t * 600.0) * exp(-25.0 * t)
				sample = (sin(TAU * 96.0 * t) * 0.53 + sin(TAU * 192.0 * t) * 0.15
					+ filtered_noise * 0.50) * envelope
		bytes.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = bytes
	if kind != LOAD_HIT:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	return stream
