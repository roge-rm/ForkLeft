extends SceneTree

const FrontEnd := preload("res://scripts/front_end.gd")
const Scene := preload("res://scenes/front_end.tscn")
const HUD := preload("res://scripts/job_hud.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const AudioMix := preload("res://scripts/audio_mix.gd")

var _front: FrontEnd
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	_front = Scene.instantiate()
	_front.options_path = "user://front-end-test-%d.cfg" % Time.get_ticks_usec()
	_front.career_path = _front.options_path + ".career"
	_front.splash_seconds = 30.0
	root.add_child(_front)
	await process_frame
	var version := str(ProjectSettings.get_setting("application/config/version"))
	_expect(version == "0.3.0" and _has_version(_front._page, version), "Splash shows the build version")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	root.push_input(key)
	await process_frame
	_expect(_front._screen == FrontEnd.Page.HOME, "Skip takes the splash to the main menu")
	_expect(_front._home_art.is_visible_in_tree(), "The main menu shows the loading bay")
	var radio := _front._radio
	_expect(radio._tracks.size() == 15, "The radio loads all 15 tracks")
	var previous := radio._previous
	radio._queue.clear()
	for rotation: int in 2:
		var heard := {}
		for track: int in 15:
			var next := radio._peek_next()
			_expect(next != previous and next not in heard, "Shuffle has no repeat within a rotation or at its boundary")
			radio._queue.pop_front()
			radio._previous = next
			previous = next
			heard[next] = true
	var outgoing := radio._players[radio._current]
	var incoming := radio._players[1 - radio._current]
	radio._play_next(incoming, 0.0001)
	radio._fade_left = radio.CROSSFADE
	radio._fade_length = radio.CROSSFADE
	radio._process(radio.CROSSFADE * 0.5)
	_expect(is_equal_approx(outgoing.volume_db, incoming.volume_db), "At the crossfade midpoint both tracks have equal gain")
	radio._process(radio.CROSSFADE * 0.5)
	_expect(not outgoing.playing and radio._players[radio._current] == incoming
		and is_equal_approx(db_to_linear(incoming.volume_db), radio.LEVEL), "The incoming track takes over at full radio gain")

	_press("Settings")
	_expect(not _front._home_art.is_visible_in_tree(), "Settings uses its own background")
	var settings := _items(_front._page, "HSlider")
	settings[0].value = 35
	settings[1].value = 70
	var music_bus := AudioServer.get_bus_index(AudioMix.MUSIC)
	var effects_bus := AudioServer.get_bus_index(AudioMix.EFFECTS)
	_expect(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.35)
		and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(effects_bus)), 0.70),
		"Music and Effects adjust separate buses")
	settings[1].value = 0
	_choose(_items(_front._page, "OptionButton")[0], 1)
	settings[0].value = 0
	_expect(not radio.enabled, "Zero mutes Music immediately")
	settings[0].value = 35
	_press("Back")
	_press("Operator")
	var old_mesh := _front._preview._model
	var inputs := _items(_front._page, "OptionButton")
	for index in inputs.size():
		_choose(inputs[index], 1)
	_expect(inputs.size() == Operator.CHOICES.size() and old_mesh != _front._preview._model,
		"Each appearance option updates the seated preview")
	var options := ConfigFile.new()
	_expect(options.load(_front.options_path) == OK, "Settings and operator changes are saved")
	_expect(AudioMix.volume(options, "music") == 35 and not options.get_value("play", "sound"), "Volume and mute choices are saved")
	for field: String in Operator.CHOICES:
		_expect(Operator.read_profile(options)[field] == 1, "Saved operator choice: " + field)
	_press("Back")

	var player := radio._players[radio._current]
	var track_before := player.stream
	_press("Contracts")
	var game := _front._game
	var hud: HUD = game.hud
	_expect(hud._office.is_visible_in_tree() and hud._job_board.is_visible_in_tree()
		and hud._lobby_summary.text == "Day 1   ·   Cash $0" and not hud._career_panel.is_visible_in_tree()
		and not hud._clock.is_visible_in_tree() and not hud._action.is_visible_in_tree(),
		"Dispatch opens on the office, with the job offers hidden")
	hud._dealer.pressed.emit()
	_expect(hud._dealer_panel.is_visible_in_tree() and not hud._career_panel.is_visible_in_tree(),
		"Dealer opens from Dispatch")
	game._android_back()
	_expect(hud._job_board.text == "Job board", "Back from the dealer returns to Dispatch")
	root.push_input(key)
	_expect(hud._career_panel.is_visible_in_tree() and hud._action.is_visible_in_tree()
		and hud._site_plan.is_visible_in_tree(), "Job board shows the offers, plan and Start shift")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	_expect(not hud._career_panel.is_visible_in_tree(), "Escape from the job board hides the offers")
	hud._job_board.pressed.emit()
	var operator: Operator = game.truck.get_node("TruckArt/Operator")
	var mesh: ArrayMesh = operator._model.get_node("Workwear/Body").mesh
	var albedos: Array[Color] = []
	for surface in mesh.get_surface_count():
		albedos.append(mesh.surface_get_material(surface).get_shader_parameter("albedo"))
	_expect(Operator.CLOTH[1] in albedos and Operator.VEST[1] in albedos, "The saved operator sits in the player truck")
	_expect(game.job_index == HUD.PAID_SHIFT and game._radio == radio and not game.controls.sound_enabled,
		"Contracts opens with the selected settings and shared radio")
	_expect(game.camera_rig.in_cab and not game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER),
		"The driver head cannot block the cab view")
	game.camera_rig.set_cab_view(false)
	_expect(game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER), "Chase view shows the driver head")
	game.hud._action.pressed.emit()
	await _steps(6)
	_expect(game.phase == Dispatch.Phase.RUNNING, "Contract starts from its Dispatch screen")
	_expect(not hud._office.is_visible_in_tree(), "The office background clears once the shift starts")
	_expect(player.playing and player.stream == track_before and player.bus == AudioMix.MUSIC,
		"The same track keeps playing from the menu through Dispatch into the shift")
	radio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(player.stream_paused and AudioServer.is_bus_mute(effects_bus), "Focus loss pauses music and silences worksite audio")
	radio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	radio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_expect(player.stream_paused, "Returning focus while backgrounded does not resume music")
	radio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(not player.stream_paused and not AudioServer.is_bus_mute(effects_bus) and player.stream == track_before,
		"Music resumes the same track and effects return")
	game.hud.pause_pressed.emit()
	_expect(paused, "The application shell preserves in-game Pause")
	game.hud.clock_out_pressed.emit()
	await _steps(5)
	game.hud._dispatch_exit.pressed.emit()
	await _steps(5)
	_expect(hud._office.is_visible_in_tree() and not hud._career_panel.is_visible_in_tree(),
		"Next day returns to the office with the job board closed")
	await _return_from_dispatch()

	for mode: String in ["Practice", "Time trials"]:
		_press(mode)
		game = _front._game
		var expected: int = HUD.FIRST_LESSON if mode == "Practice" else 0
		_expect(game.job_index == expected and game.hud._main_menu.visible and not game.hud._dispatch.visible,
			"Main menu opens " + mode)
		game.select_job(HUD.PAID_SHIFT)
		await _steps(4)
		_expect(game.job_index == expected, "The selected mode owns its course picker")
		await _return_from_dispatch()
	_expect(_front._radio == radio and radio.enabled, "Music settings remain applied across modes")
	for audio: AudioStreamPlayer in radio._players:
		audio.stop()
	track_before = null
	DirAccess.remove_absolute(_front.options_path)
	DirAccess.remove_absolute(_front.career_path)
	_front.queue_free()
	await process_frame
	if _failures == 0:
		print("Front end passed: launch, all modes, settings, shared radio and saved seated operator.")
	quit(mini(_failures, 1))


func _return_from_dispatch() -> void:
	_front._game.hud._main_menu.pressed.emit()
	await process_frame
	await process_frame
	_expect(_front._screen == FrontEnd.Page.HOME and _front._game == null, "Dispatch returns to Main menu")


func _press(title: String) -> void:
	for button: Button in _items(_front._page, "Button"):
		if button.text == title:
			button.pressed.emit()
			return
	_expect(false, "Menu button is present: " + title)


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _items(node: Node, type: String) -> Array[Node]:
	return node.find_children("*", type, true, false)


func _has_version(node: Node, version: String) -> bool:
	for label: Label in _items(node, "Label"):
		if label.text == version:
			return true
	return false


func _steps(count: int) -> void:
	for step in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
