extends Node

const AudioBank := preload("res://audio/worksite.res")
const AudioMix := preload("res://scripts/audio_mix.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound
const Truck := preload("res://scripts/truck.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Breakable := preload("res://scripts/breakable_carton.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const Shell := preload("res://art/kit/receiving_shell.gd")

@onready var _controls = get_parent()
@onready var _truck = get_node("../../Truck")
@onready var _mast = _truck.get_node("MastMount")

var _loops: Dictionary[int, AudioStreamPlayer] = {}
var _levels: Dictionary[int, float] = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _dock: AudioStreamPlayer3D
var _cue: AudioStreamPlayer
var _variant: Dictionary[int, int] = {}
var _impact_delay: Dictionary[int, float] = {}
var _rng := RandomNumberGenerator.new()
var _age := 0.0
var _dock_delay := 0.0
var _inside := false
var _yard_ambience := false
var _timber_ambience := false
var _shop_ambience := false
var _last_height := 0.0
var _last_tilt := 0.0
var _last_attachment := Vector3.ZERO
var _loads: Array[Pallet] = []
var _doorway := Shell.DOCK
var _site_props: Array[RigidBody3D] = []
var _last_load_velocity: Dictionary[Pallet, Vector3] = {}
var _tine_contacts: Array[Pallet] = []
var _warning_time := 0.0
# Rain loop on rain shifts, set by Dispatch with the shift's condition.
var rain := false
# Quiet drive upgrade: engine and motor loops play at this share of their level.
const QUIET_DRIVE := 0.5
var quiet_drive := false


func _ready() -> void:
	name = "TruckFeedback"
	for sound: int in [Sound.IDLE, Sound.POWER, Sound.PUMP, Sound.LOWER,
			Sound.ROLL, Sound.SCRUB, Sound.VENT, Sound.AIR, Sound.ELECTRIC, Sound.DIESEL_IDLE, Sound.DIESEL_POWER, Sound.RAIN]:
		var player := AudioStreamPlayer.new()
		player.bus = AudioMix.EFFECTS
		_loops[sound] = player
		_levels[sound] = 0.0
		add_child(player)
	for index: int in 5:
		_voices.append(_spatial_player(24.0))
	_dock = _spatial_player(17.0)
	_cue = AudioStreamPlayer.new()
	_cue.bus = AudioMix.EFFECTS
	add_child(_cue)
	_dock.position = Shell.DOCK + Vector3(0, 1.7, 1.0)
	_truck.fork_struck.connect(_on_fork_struck)
	_truck.hazard_struck.connect(func(_kind: String, _severity: float) -> void:
		_controls.pulse(55))


func set_loads(loads: Array) -> void:
	for load: Pallet in _loads:
		if is_instance_valid(load):
			load.body_entered.disconnect(_on_load_contact.bind(load))
			load.cargo_crushed.disconnect(_on_carton_break)
	_loads.assign(loads)
	_last_load_velocity.clear()
	_tine_contacts.clear()
	for load: Pallet in _loads:
		load.contact_monitor = true
		load.body_entered.connect(_on_load_contact.bind(load))
		load.cargo_crushed.connect(_on_carton_break)


func set_site(inside: bool, scenery: Array[Node], shed := Vector3.INF, extractor := Vector3.INF, timber := false,
		doorway := Vector3.INF) -> void:
	for prop: RigidBody3D in _site_props:
		if not is_instance_valid(prop):
			continue
		if prop is Breakable:
			prop.impact_break.disconnect(_on_carton_break)
		elif prop is RackFrame:
			prop.supports_broken.disconnect(_on_rack_fall)
	_site_props.clear()
	for prop: Node in scenery:
		if prop is Breakable:
			prop.impact_break.connect(_on_carton_break)
			_site_props.append(prop)
		elif prop is RackFrame:
			prop.supports_broken.connect(_on_rack_fall)
			_site_props.append(prop)
	_inside = inside
	_yard_ambience = shed != Vector3.INF
	_timber_ambience = timber
	_shop_ambience = extractor != Vector3.INF
	_doorway = Shell.DOCK if doorway == Vector3.INF else doorway
	_dock.position = shed + Vector3.UP * 1.7 if _yard_ambience else _doorway + Vector3(0, 1.7, 1.0)
	if _shop_ambience:
		_dock.position = extractor + Vector3.UP * 2.6
	_dock_delay = _rng.randf_range(8.0, 16.0)
	_impact_delay.clear()
	for player: AudioStreamPlayer3D in _voices:
		player.stop()
	_dock.stop()


func _physics_process(delta: float) -> void:
	var height_change: float = _mast.height - _last_height
	var tilt_change := absf(_mast.tilt - _last_tilt)
	var attachment := Vector3(_mast.side_shift, _mast.half_spacing, _mast.reach_extension)
	var adjusting := _last_attachment.distance_to(attachment) > 0.0001
	var lifting: bool = _controls.lift > 0.01 and height_change > 0.0001 and height_change < 0.05
	var lowering: bool = _controls.lift < -0.01 and height_change < -0.0001 and height_change > -0.05
	var tilting := absf(_controls.tilt) > 0.01 and tilt_change > 0.0001 and tilt_change < 0.05
	adjusting = adjusting and (absf(_controls.fork_shift) > 0.01 or absf(_controls.fork_spread) > 0.01
		or absf(_controls.reach) > 0.01)
	_last_height = _mast.height
	_last_tilt = _mast.tilt
	_last_attachment = attachment
	_update_warning(delta, _controls.driving_enabled and not _truck.freeze)

	var sound := _is_working()
	_age += delta
	var load_kg := _carried_mass(sound and lifting)
	_update_truck_mix(delta, sound, lifting, lowering, tilting or adjusting, load_kg)
	_update_site_mix(delta, sound)
	if not _controls.sound_enabled:
		for player: AudioStreamPlayer3D in _voices:
			player.stop()
		_dock.stop()
	for load: Pallet in _loads:
		_last_load_velocity[load] = load.linear_velocity


func _carried_mass(play_chain: bool) -> float:
	var kg := 0.0
	for load: Pallet in _loads:
		if load.container_locked or (load.tine_truck == _truck and load.tine_contact):
			kg += load.mass
			if load not in _tine_contacts:
				_tine_contacts.append(load)
				_controls.pulse(26)
				if play_chain:
					_play_at(Sound.CHAIN, load.global_position, 0.40)
		else:
			_tine_contacts.erase(load)
	return kg


func _update_truck_mix(delta: float, sound: bool, lifting: bool, lowering: bool, trimming: bool, kg: float) -> void:
	var speed := Vector2(_truck.linear_velocity.x, _truck.linear_velocity.z).length()
	var travel := clampf(speed / 5.0, 0.0, 1.0)
	var scrub := clampf((_truck.tire_scrub - 0.10) / 2.2, 0.0, 1.0)
	var capacity: float = Truck.PROFILES[_truck.profile_index].capacity
	var payload := clampf(kg / capacity, 0.0, 1.0)
	var effort := clampf(_truck.drive_effort + (0.18 + 0.22 * payload if lifting else 0.0), 0.0, 1.0)
	var rpm := clampf(travel * 0.63 + effort * 0.72, 0.0, 1.0)
	var drift := 0.014 * sin(_age * 0.74) + 0.007 * sin(_age * 1.77)
	var cab_gain := 1.06 if _controls.cab_view else 0.91
	var engine_gain := cab_gain * (QUIET_DRIVE if quiet_drive else 1.0)
	var lpg: bool = sound and _truck.profile_index == Truck.COUNTERBALANCE
	_mix(Sound.IDLE, (0.44 - rpm * 0.26) * engine_gain if lpg else 0.0, 0.99 + rpm * 0.50 + drift, delta)
	_mix(Sound.POWER, rpm * (0.14 + effort * 0.25) * engine_gain if lpg else 0.0,
		0.83 + 0.66 * rpm + drift, delta)
	var diesel: bool = sound and Truck.PROFILES[_truck.profile_index].get("diesel", false)
	var diesel_pitch: float = {Truck.ROUGH_HEAVY: 0.87, Truck.INDUSTRIAL: 0.80,
		Truck.HANDLER: 0.72}.get(_truck.profile_index, 1.0)
	_mix(Sound.DIESEL_IDLE, (0.48 - rpm * 0.31) * engine_gain if diesel else 0.0,
		(0.94 + 0.58 * rpm) * diesel_pitch + drift * 1.4, delta)
	_mix(Sound.DIESEL_POWER, rpm * (0.16 + effort * 0.29) * engine_gain if diesel else 0.0,
		(0.81 + 0.57 * rpm) * diesel_pitch + drift, delta)
	var compact: bool = _truck.profile_index == Truck.COMPACT
	var electric: bool = sound and Truck.PROFILES[_truck.profile_index].get("electric", false)
	var whine := clampf((speed - 0.09) / (4.91 if compact else 3.11), 0.0, 1.0)
	var motor_gain: float = (whine * 0.19 + _truck.drive_effort * 0.13) * engine_gain
	_mix(Sound.ELECTRIC, motor_gain if electric else 0.0,
		(0.56 if compact else 0.64) + whine * 0.86 + _truck.drive_effort * 0.08 + drift, delta)
	var pump := (0.21 + 0.23 * payload) if lifting else (0.15 if trimming else 0.0)
	_mix(Sound.PUMP, pump * cab_gain if sound else 0.0, (0.92 if compact else 1.0) - 0.14 * payload + drift, delta)
	_mix(Sound.LOWER, 0.25 * cab_gain if sound and lowering else 0.0, 0.97 + drift, delta)
	var on_floor: bool = sound and _truck.grounded
	_mix(Sound.ROLL, travel * 0.22 * cab_gain if on_floor else 0.0, 0.76 + travel * 0.57, delta)
	var braking := clampf(_controls.brake_amount * travel, 0.0, 1.0)
	_mix(Sound.SCRUB, minf(0.46, scrub * 0.39 + braking * 0.40) if on_floor else 0.0,
		0.86 + 0.36 * scrub + drift, delta)


func _update_site_mix(delta: float, sound: bool) -> void:
	# A touch quieter in cab view, under the guard.
	_mix(Sound.RAIN, (0.34 if _controls.cab_view else 0.42) if sound and rain else 0.0,
		1.0 + 0.01 * sin(_age * 0.21), delta)
	if _shop_ambience:
		var proximity := 1.0 - clampf(_truck.global_position.distance_to(_dock.position) / 14.0, 0.0, 1.0)
		_mix(Sound.VENT, 0.09 + 0.13 * proximity if sound else 0.0, 0.78 + 0.012 * sin(_age * 0.39), delta)
		_mix(Sound.AIR, 0.0, 1.0, delta)
		if sound:
			_dock_delay -= delta
			if _dock_delay <= 0.0:
				_dock_delay = _rng.randf_range(13.0, 29.0)
				_dock.stream = AudioBank.clip(Sound.DOCK, _next_take(Sound.DOCK), true)
				_dock.pitch_scale = _rng.randf_range(0.80, 0.96)
				_dock.volume_db = -17.0
				_dock.play()
		return
	var threshold := clampf((_truck.global_position.distance_to(_doorway) - 0.5) / 7.0, 0.0, 1.0)
	if _truck.global_position.z >= _doorway.z:
		threshold *= 0.3
	_mix(Sound.VENT, lerpf(0.08, 0.20, threshold) if sound and _inside else 0.0,
		0.98 + 0.012 * sin(_age * 0.39), delta)
	var air := 0.22 * (1.0 - threshold) if _inside else 0.0
	if _yard_ambience:
		air = 0.30 if _timber_ambience else 0.26
	_mix(Sound.AIR, air if sound else 0.0,
		0.98 + 0.029 * sin(_age * 0.53), delta)
	if not sound or not (_inside or _yard_ambience):
		return
	_dock_delay -= delta
	if _dock_delay <= 0.0:
		_dock_delay = _rng.randf_range(17.0, 39.0)
		_dock.stream = AudioBank.clip(Sound.DOCK, _next_take(Sound.DOCK), _inside)
		_dock.pitch_scale = _rng.randf_range(0.83, 1.18) * (0.84 if _timber_ambience else 1.0)
		_dock.volume_db = -19.0 if _timber_ambience else -14.0
		_dock.play()


func _update_warning(delta: float, enabled: bool) -> void:
	if not enabled:
		_warning_time = 0.0
		_controls.stability_warning = false
		return
	var weak_support: bool = _truck.grounded and _truck.support_margin < 0.22
	var leaning: bool = _truck.global_basis.y.y < 0.965
	_warning_time = clampf(_warning_time + delta * (1.0 if weak_support or leaning else -0.45), 0.0, 0.20)
	_controls.stability_warning = _warning_time >= (0.05 if _controls.stability_warning else 0.10)


## Plays a shift notice cue, heard the same wherever the truck is.
func play_cue(sound: Sound) -> void:
	if not _controls.sound_enabled:
		return
	_cue.stream = AudioBank.clip(sound)
	_cue.volume_db = -6.0 if sound == Sound.CHIME else -10.0
	_cue.play()


func _on_load_contact(body: Node, load: Pallet) -> void:
	if not _is_working():
		return
	var velocity: Vector3 = _last_load_velocity.get(load, Vector3.ZERO)
	if body is RigidBody3D:
		velocity -= body.linear_velocity
	var impact := velocity.length()
	if impact > 0.20:
		_play_at(Sound.STEEL if load.steel_stillage else Sound.WOOD, load.global_position,
			clampf(impact * 0.52, 0.16, 1.0))


func _on_fork_struck(at: Vector3, strength: float) -> void:
	_controls.pulse(40)
	_play_at(Sound.STEEL, at, strength)


func _on_carton_break(carton: RigidBody3D) -> void:
	var impact := Sound.CARTON
	if carton is Pallet:
		if carton.steel_stillage:
			impact = Sound.STEEL
		elif carton.timber_bundle:
			impact = Sound.WOOD
	_play_at(impact, carton.global_position, 0.89)


func _on_rack_fall(frame: RigidBody3D, _feet: Array[CollisionShape3D], _direction: Vector3) -> void:
	_play_at(Sound.RACK, frame.global_position, 1.0)


func _is_working() -> bool:
	return _controls.driving_enabled and _controls.sound_enabled and not _truck.freeze and not get_tree().paused


func _play_at(sound: Sound, at: Vector3, strength: float) -> void:
	if not _is_working() or _age < _impact_delay.get(sound, 0.0):
		return
	_impact_delay[sound] = _age + (0.27 if sound == Sound.RACK else 0.11)
	for voice: AudioStreamPlayer3D in _voices:
		if not voice.playing:
			voice.stream = AudioBank.clip(sound, _next_take(sound), _inside)
			voice.position = at
			voice.pitch_scale = _rng.randf_range(0.94, 1.06)
			voice.volume_db = linear_to_db(strength * 0.66)
			voice.play()
			return


func _next_take(sound: Sound) -> int:
	var take := _rng.randi_range(0, 2)
	if _variant.has(sound):
		take = (_variant[sound] + _rng.randi_range(1, 2)) % 3
	_variant[sound] = take
	return take


func _spatial_player(reach: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = AudioMix.EFFECTS
	player.top_level = true
	player.max_distance = reach
	player.unit_size = 3.5
	add_child(player)
	return player


func _mix(sound: Sound, target: float, pitch: float, delta: float) -> void:
	var player := _loops[sound]
	var level := move_toward(_levels[sound], target, delta * (2.2 if target > _levels[sound] else 1.6))
	_levels[sound] = level
	if level <= 0.001:
		player.stop()
		return
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(level)
	if not player.playing:
		var stream: AudioStreamWAV = AudioBank.clip(sound)
		player.stream = stream
		var loop_duration := float(stream.loop_end) / stream.mix_rate
		player.play(_rng.randf() * loop_duration)
