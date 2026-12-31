extends Node

const MUSIC_DIR := "res://audio/music/"
const CROSSFADE := 2.0
const LEVEL := 0.28
const AudioMix := preload("res://scripts/audio_mix.gd")

var enabled := true:
	set(value):
		enabled = value
		_update_pause()
var _background := false
var _unfocused := false
var _tracks: Array[AudioStream] = []
var _queue: Array[int] = []
var _previous := -1
var _players: Array[AudioStreamPlayer] = []
var _current := 0
var _fade_left := 0.0
var _fade_length := 0.0
var _call: WeakRef
var _gain := 1.0


func follow_call(card: Control) -> void:
	_call = weakref(card)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index: int in 2:
		var player := AudioStreamPlayer.new()
		player.bus = AudioMix.MUSIC
		add_child(player)
		_players.append(player)
	for file: String in ResourceLoader.list_directory(MUSIC_DIR):
		if file.get_extension().to_lower() != "ogg":
			continue
		var track := load(MUSIC_DIR + file) as AudioStreamOggVorbis
		if track != null and track.get_length() > 0.0:
			track.loop = false
			_tracks.append(track)
	_update_focus()


func has_tracks() -> bool:
	return not _tracks.is_empty()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED:
			_background = what == NOTIFICATION_APPLICATION_PAUSED
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			_unfocused = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		_:
			return
	_update_focus()


func _update_focus() -> void:
	_update_pause()
	AudioServer.set_bus_mute(AudioServer.get_bus_index(AudioMix.EFFECTS), _background or _unfocused)


func _update_pause() -> void:
	for player: AudioStreamPlayer in _players:
		player.stream_paused = not enabled or _background or _unfocused


func _process(delta: float) -> void:
	if not enabled or _background or _unfocused or not has_tracks():
		return
	var outgoing := _players[_current]
	var card: Control = _call.get_ref() if _call else null
	var target := 0.45 if card and card.is_visible_in_tree() else 1.0
	_gain = move_toward(_gain, target, delta * (4.0 if target < _gain else 1.5))
	var level := LEVEL * _gain
	if _fade_left > 0.0:
		_fade_left = maxf(0.0, _fade_left - delta)
		var amount := 1.0 - _fade_left / _fade_length
		outgoing.volume_db = linear_to_db(maxf(0.0001, level * cos(amount * PI * 0.5)))
		_players[1 - _current].volume_db = linear_to_db(maxf(0.0001, level * sin(amount * PI * 0.5)))
		if _fade_left == 0.0:
			outgoing.stop()
			_current = 1 - _current
		return
	if not outgoing.playing:
		_play_next(outgoing, level)
		return
	outgoing.volume_db = linear_to_db(level)
	var length := outgoing.stream.get_length()
	var remaining := length - outgoing.get_playback_position()
	var next := _tracks[_peek_next()]
	var fade := minf(CROSSFADE, minf(length, next.get_length()) * 0.25)
	if remaining <= fade and remaining > 0.0:
		_fade_length = remaining
		_fade_left = remaining
		_play_next(_players[1 - _current], 0.0001)


func _peek_next() -> int:
	if _queue.is_empty():
		for index: int in _tracks.size():
			_queue.append(index)
		_queue.shuffle()
		if _queue.size() > 1 and _queue[0] == _previous:
			var swap := randi_range(1, _queue.size() - 1)
			_queue[0] = _queue[swap]
			_queue[swap] = _previous
	return _queue[0]


func _play_next(player: AudioStreamPlayer, level: float) -> void:
	_previous = _peek_next()
	_queue.pop_front()
	player.stream = _tracks[_previous]
	player.volume_db = linear_to_db(level)
	player.play()
